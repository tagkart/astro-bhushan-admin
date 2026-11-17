import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import '../api/api_client.dart';
import '../api/calls_api.dart';
import '../core/call_engine.dart';
import '../core/call_session_service.dart';
import '../core/web_call_bridge.dart';
import '../core/constants.dart';
import '../models/call.dart';
import '../models/call_rtc.dart';

// ── Call History ──────────────────────────────────────────────────────────────

class CallHistoryState {
  final List<CallRecord> calls;
  final int total;
  final int page;
  final bool isLoading;
  final bool isLoadingMore;
  final String? error;
  final String query;
  final String statusFilter;

  const CallHistoryState({
    this.calls = const [],
    this.total = 0,
    this.page = 1,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.error,
    this.query = '',
    this.statusFilter = '',
  });

  bool get hasMore => calls.length < total;

  CallHistoryState copyWith({
    List<CallRecord>? calls,
    int? total,
    int? page,
    bool? isLoading,
    bool? isLoadingMore,
    String? error,
    String? query,
    String? statusFilter,
    bool clearError = false,
  }) =>
      CallHistoryState(
        calls: calls ?? this.calls,
        total: total ?? this.total,
        page: page ?? this.page,
        isLoading: isLoading ?? this.isLoading,
        isLoadingMore: isLoadingMore ?? this.isLoadingMore,
        error: clearError ? null : (error ?? this.error),
        query: query ?? this.query,
        statusFilter: statusFilter ?? this.statusFilter,
      );
}

class CallHistoryNotifier extends StateNotifier<CallHistoryState> {
  CallHistoryNotifier() : super(const CallHistoryState()) {
    fetch();
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, clearError: true, page: 1, calls: []);
    try {
      final result = await CallsApi.instance.fetchCalls(
        page: 1,
        query: state.query,
        status: state.statusFilter,
      );
      state = state.copyWith(
        calls: result.calls,
        total: result.total,
        page: 1,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> loadMore() async {
    if (state.isLoadingMore || !state.hasMore) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final nextPage = state.page + 1;
      final result = await CallsApi.instance.fetchCalls(
        page: nextPage,
        query: state.query,
        status: state.statusFilter,
      );
      state = state.copyWith(
        calls: [...state.calls, ...result.calls],
        total: result.total,
        page: nextPage,
        isLoadingMore: false,
      );
    } catch (e) {
      state = state.copyWith(isLoadingMore: false, error: e.toString());
    }
  }

  void setQuery(String q) {
    state = state.copyWith(query: q);
    fetch();
  }

  void setStatusFilter(String s) {
    state = state.copyWith(statusFilter: s);
    fetch();
  }
}

final callHistoryProvider =
    StateNotifierProvider<CallHistoryNotifier, CallHistoryState>(
  (_) => CallHistoryNotifier(),
);

// ── Live call (callkit + ZEGO) ────────────────────────────────────────────────
//
// Flow: callkit Accept -> accept API (ZEGO token) -> join ZEGO room ->
// callkit setCallConnected. The ZEGO engine lives in CallSessionService, not
// in a widget, so the call keeps going when the admin leaves the call screen.

class IncomingCallState {
  final IncomingCallRequest? active; // the call being connected / live
  final ZegoSession? session;
  final String? callkitId;           // id of the callkit call (for endCall)
  final bool isConnecting;
  final bool inCall;                 // ZEGO connected, audio flowing
  final DateTime? connectedAt;
  final bool muted;
  final bool speakerOn;
  final String? error;
  final bool useWeb;                 // audio runs in the hidden WebView

  const IncomingCallState({
    this.active,
    this.session,
    this.callkitId,
    this.isConnecting = false,
    this.inCall = false,
    this.connectedAt,
    this.muted = false,
    this.speakerOn = false,
    this.error,
    this.useWeb = false,
  });

  /// True while a call is connecting or live.
  bool get hasCall => active != null && (isConnecting || inCall);

  IncomingCallState copyWith({
    ZegoSession? session,
    bool? isConnecting,
    bool? inCall,
    DateTime? connectedAt,
    bool? muted,
    bool? speakerOn,
  }) =>
      IncomingCallState(
        active: active,
        session: session ?? this.session,
        callkitId: callkitId,
        isConnecting: isConnecting ?? this.isConnecting,
        inCall: inCall ?? this.inCall,
        connectedAt: connectedAt ?? this.connectedAt,
        muted: muted ?? this.muted,
        speakerOn: speakerOn ?? this.speakerOn,
        error: error,
        useWeb: useWeb,
      );
}

class IncomingCallNotifier extends StateNotifier<IncomingCallState> {
  IncomingCallNotifier() : super(const IncomingCallState()) {
    // While a call is live, poll the server so a web-side hang-up ends it here.
    _timer = Timer.periodic(
        AppConstants.incomingCallPollInterval, (_) => _checkRemoteStatus());
  }

  final _zego = CallSessionService.instance;
  Timer? _timer;
  Timer? _webTimeout;
  bool _ending = false;

  /// Admin tapped Accept on the callkit screen (or a cold start found an
  /// accepted callkit call). Safe to call twice for the same request.
  Future<void> acceptFromCallkit({
    required int requestId,
    required String callkitId,
    String name = '',
    String userCode = '',
    String kind = 'audio',
    bool fromRecovery = false,
  }) async {
    if (state.active?.requestId == requestId && state.hasCall) return;
    if (state.hasCall) {
      final cur = state;
      // Request ids only grow. If the current call is still connecting and
      // this one is newer, the current one is a stale callkit entry picked
      // up on app resume: drop it and take the real call.
      if (!cur.inCall && requestId > (cur.active?.requestId ?? 0)) {
        debugPrint('[Call] replacing connecting call ${cur.active?.requestId} with $requestId');
        if (cur.callkitId != null) await _endCallkit(cur.callkitId!);
        // The old accept (if still in flight) sees the change and ends itself
      } else {
        // A different call is already live — drop the new one.
        await _endCallkit(callkitId);
        return;
      }
    }

    final req = IncomingCallRequest(
      requestId: requestId,
      channel: '',
      userId: 0,
      name: name,
      userCode: userCode,
      kind: kind,
    );
    state = IncomingCallState(
        active: req, callkitId: callkitId, isConnecting: true);

    // 1. Accept on the server -> billing starts, ZEGO token returned
    final ZegoSession session;
    try {
      session = await CallsApi.instance.acceptCall(requestId);
    } catch (e) {
      final err = ApiClient.parseError(e);
      // 404 = not ringing any more. If the server says "accepted", this call
      // was already answered (e.g. by an earlier accept for the same call):
      // do NOT end the callkit call, that would hang up the live call.
      var alreadyAccepted = false;
      if (err.statusCode == 404) {
        try {
          final st = await CallsApi.instance.fetchCallStatus(requestId);
          alreadyAccepted = st['status'] == 'accepted';
        } catch (_) {}
      }
      if (alreadyAccepted) {
        debugPrint('[Call] accept $requestId: already accepted elsewhere, leaving callkit alone');
        if (mounted && state.active?.requestId == requestId && !state.inCall) {
          state = const IncomingCallState();
        }
        return;
      }
      await _endCallkit(callkitId);
      // Another call may have taken over meanwhile: leave its state alone
      if (!mounted || state.active?.requestId != requestId) return;
      debugPrint('[Call] accept $requestId failed (${err.statusCode}): ${err.message}');
      if (fromRecovery && err.statusCode == 404) {
        // Stale callkit entry from an old call: clean up silently
        state = const IncomingCallState();
      } else if (err.statusCode == 404) {
        state = const IncomingCallState(
            error: 'Call no longer available (caller hung up or it timed out).');
      } else {
        state = IncomingCallState(error: _clean(err));
      }
      return;
    }
    if (!mounted || state.active?.requestId != requestId) {
      // Hung up while the accept request was in flight
      try { await CallsApi.instance.endCall(requestId); } catch (_) {}
      return;
    }
    // Web engine: the hidden WebView (WebCallHost) joins the room itself.
    if (await CallEnginePref.load() == CallEngine.web) {
      if (!mounted || state.active?.requestId != requestId) {
        try { await CallsApi.instance.endCall(requestId); } catch (_) {}
        return;
      }
      state = IncomingCallState(
        active: req,
        callkitId: callkitId,
        isConnecting: true,
        session: session,
        useWeb: true,
      );
      _webTimeout?.cancel();
      _webTimeout = Timer(const Duration(seconds: 30), () {
        if (state.active?.requestId == requestId && state.isConnecting) {
          onWebFailed(requestId, 'Call connect timed out');
        }
      });
      return;
    }
    state = state.copyWith(session: session);

    // 2. Join the ZEGO room
    try {
      _zego.onRemoteLeft = () { hangUp(reason: 'zego-remote-left'); };
      await _zego.connect(session);
    } catch (e) {
      await _zego.disconnect();
      try { await CallsApi.instance.endCall(requestId); } catch (_) {}
      await _endCallkit(callkitId);
      if (mounted) {
        state = IncomingCallState(error: 'Call connect failed: ${_clean(e)}');
      }
      return;
    }
    if (!mounted || state.active?.requestId != requestId) {
      await _zego.disconnect(); // hung up while joining
      return;
    }

    // 3. Live — tell callkit so the ongoing call shows as connected
    state = state.copyWith(
        isConnecting: false, inCall: true, connectedAt: DateTime.now());
    try { await FlutterCallkitIncoming.setCallConnected(callkitId); } catch (_) {}
  }

  /// End the live call from this side (call screen, banner, callkit Hang Up,
  /// or because the web user left). Safe to call more than once.
  Future<void> hangUp({String reason = 'user'}) async {
    final req = state.active;
    if (req == null || _ending) return;
    _ending = true;
    debugPrint('[Call] hangUp reason=$reason connecting=${state.isConnecting} inCall=${state.inCall}');
    // Ended by something other than the admin while still connecting:
    // tell the admin why instead of dropping the call silently.
    final dropped = state.isConnecting && reason != 'user';
    final callkitId = state.callkitId;
    final wasWeb = state.useWeb;
    _webTimeout?.cancel();
    if (wasWeb) {
      // Log out of the room before the WebView is unmounted
      await WebCallBridge.instance.end();
    }
    state = const IncomingCallState(); // banner + call screen go away now
    if (wasWeb) {
      await NativeAudio.endCall();
    } else {
      await _zego.disconnect();
    }
    try { await CallsApi.instance.endCall(req.requestId); } catch (_) {}
    if (callkitId != null) await _endCallkit(callkitId);
    _ending = false;
    if (dropped && mounted) {
      state = IncomingCallState(error: 'Call ended while connecting ($reason)');
    }
  }

  /// Callkit ENDED event. Fires when the admin taps Hang Up on the ongoing
  /// call notification, and also as an echo of our own endCall() — the echo
  /// is ignored because the state is already cleared by then.
  void onCallkitEnded(int requestId) {
    if (state.active?.requestId == requestId) hangUp(reason: 'callkit-ended');
  }

  /// Callkit DECLINE event (admin rejected the ringing call).
  Future<void> declineFromCallkit(int requestId) async {
    // A DECLINE for a call we already accepted is an echo, not a real
    // decline: never let it wipe the live call.
    if (state.active?.requestId == requestId && state.hasCall) {
      debugPrint('[Call] ignoring DECLINE echo for live call $requestId');
      return;
    }
    try { await CallsApi.instance.declineCall(requestId); } catch (_) {}
    if (state.active?.requestId == requestId) {
      state = const IncomingCallState();
    }
  }

  Future<void> toggleMute() async {
    final muted = !state.muted;
    state = state.copyWith(muted: muted);
    if (state.useWeb) {
      await WebCallBridge.instance.setMute(muted);
    } else {
      await _zego.setMuted(muted);
    }
  }

  Future<void> toggleSpeaker() async {
    final on = !state.speakerOn;
    state = state.copyWith(speakerOn: on);
    if (state.useWeb) {
      await NativeAudio.setSpeaker(on);
    } else {
      await _zego.setSpeaker(on);
    }
  }

  /// WebView joined the ZEGO room and audio is flowing.
  Future<void> onWebConnected(int requestId) async {
    if (state.active?.requestId != requestId || !state.isConnecting) return;
    _webTimeout?.cancel();
    final callkitId = state.callkitId;
    state = state.copyWith(
        isConnecting: false, inCall: true, connectedAt: DateTime.now());
    await NativeAudio.startCall();
    if (callkitId != null) {
      try { await FlutterCallkitIncoming.setCallConnected(callkitId); } catch (_) {}
    }
  }

  /// WebView could not join (page error, ZEGO error, timeout).
  Future<void> onWebFailed(int requestId, String msg) async {
    if (state.active?.requestId != requestId || _ending) return;
    _ending = true;
    _webTimeout?.cancel();
    final callkitId = state.callkitId;
    state = const IncomingCallState();
    try { await WebCallBridge.instance.end(); } catch (_) {}
    await NativeAudio.endCall();
    try { await CallsApi.instance.endCall(requestId); } catch (_) {}
    if (callkitId != null) await _endCallkit(callkitId);
    _ending = false;
    if (mounted) state = IncomingCallState(error: 'Call connect failed: $msg');
  }

  void clearError() {
    if (state.error != null && !state.hasCall) {
      state = const IncomingCallState();
    }
  }

  Future<void> _checkRemoteStatus() async {
    final req = state.active;
    if (req == null || !state.inCall || _ending) return;
    try {
      final data = await CallsApi.instance.fetchCallStatus(req.requestId);
      final status = data['status'] as String? ?? '';
      if ((status == 'ended' || status == 'declined' || status == 'missed') &&
          state.active?.requestId == req.requestId) {
        await hangUp(reason: 'server-status-$status');
      }
    } catch (_) {}
  }

  Future<void> _endCallkit(String callkitId) async {
    try { await FlutterCallkitIncoming.endCall(callkitId); } catch (_) {}
  }

  String _clean(Object e) {
    var msg = e.toString()
        .replaceAll('Exception: ', '')
        .replaceAll('ApiException: ', '');
    final m = RegExp(r'"error"\s*:\s*"([^"]+)"').firstMatch(msg);
    if (m != null) msg = m.group(1)!;
    return msg;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _webTimeout?.cancel();
    super.dispose();
  }
}

final incomingCallProvider =
    StateNotifierProvider<IncomingCallNotifier, IncomingCallState>(
  (_) => IncomingCallNotifier(),
);

/// True while ActiveCallScreen is on screen (the banner hides itself then).
final callScreenOpenProvider = StateProvider<bool>((_) => false);
