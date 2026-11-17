import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/calls_api.dart';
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

// ── Incoming Call (RTC) ───────────────────────────────────────────────────────

class IncomingCallState {
  final List<IncomingCallRequest> incoming;
  final IncomingCallRequest? active; // currently ringing
  final ZegoSession? session; // set after accept
  final bool isConnecting;
  final bool inCall;
  final String? error;

  const IncomingCallState({
    this.incoming = const [],
    this.active,
    this.session,
    this.isConnecting = false,
    this.inCall = false,
    this.error,
  });

  IncomingCallState copyWith({
    List<IncomingCallRequest>? incoming,
    IncomingCallRequest? active,
    ZegoSession? session,
    bool? isConnecting,
    bool? inCall,
    String? error,
    bool clearActive = false,
    bool clearSession = false,
    bool clearError = false,
  }) =>
      IncomingCallState(
        incoming: incoming ?? this.incoming,
        active: clearActive ? null : (active ?? this.active),
        session: clearSession ? null : (session ?? this.session),
        isConnecting: isConnecting ?? this.isConnecting,
        inCall: inCall ?? this.inCall,
        error: clearError ? null : (error ?? this.error),
      );
}

class IncomingCallNotifier extends StateNotifier<IncomingCallState> {
  IncomingCallNotifier() : super(const IncomingCallState()) {
    _startPolling();
  }

  Timer? _timer;

  void _startPolling() {
    _timer = Timer.periodic(
        AppConstants.incomingCallPollInterval, (_) => _pollIncoming());
  }

  Future<void> _pollIncoming() async {
    // Only check status if already in an active call (detect remote hang-up)
    // Do NOT show IncomingCallScreen from polling — callkit handles incoming UI
    if (state.inCall && state.active != null) {
      await _checkActiveCallStatus();
    }
  }

  /// Poll call status when in call — detects user hang-up from web/app
  Future<void> _checkActiveCallStatus() async {
    try {
      final req = state.active!;
      // Check call_requests status for this request
      final data = await CallsApi.instance.fetchCallStatus(req.requestId);
      final status = data['status'] as String? ?? '';
      // If user ended/declined — reset state
      if (status == 'ended' || status == 'declined' || status == 'missed') {
        state = state.copyWith(
          inCall: false,
          clearActive: true,
          clearSession: true,
        );
      }
    } catch (_) {}
  }

  Future<ZegoSession?> accept(int requestId) async {
    state = state.copyWith(isConnecting: true, clearError: true);
    try {
      final session = await CallsApi.instance.acceptCall(requestId);
      state = state.copyWith(
        session: session,
        isConnecting: false,
        inCall: true,
      );
      return session;
    } catch (e) {
      state = state.copyWith(isConnecting: false, error: e.toString());
      return null;
    }
  }

  /// Called by callkit Accept event — calls accept API directly then marks inCall
  /// so IncomingCallListener can push ActiveCallScreen with proper session/token
  Future<void> acceptFromCallkit(
      int requestId, String name, String userCode, String kind) async {
    // 1. Set active request so IncomingCallScreen has call data if needed
    final req = IncomingCallRequest(
      requestId: requestId,
      name:      name,
      userCode:  userCode,
      kind:      kind,
      channel:   '',
      userId:    0,
    );
    state = state.copyWith(incoming: [req], active: req, isConnecting: true);

    // 2. Call accept API to get ZEGO session with token
    try {
      final session = await CallsApi.instance.acceptCall(requestId);
      state = state.copyWith(
        session:      session,
        isConnecting: false,
        inCall:       true,
      );
    } catch (e) {
      state = state.copyWith(
        isConnecting: false,
        clearActive:  true,
        error:        e.toString(),
      );
    }
  }

  /// Called by callkit Accept event — sets active call so Flutter screen shows
  void setIncomingFromCallkit(
      int requestId, String name, String userCode, String kind) {
    final req = IncomingCallRequest(
      requestId: requestId,
      name:      name,
      userCode:  userCode,
      kind:      kind,
      channel:   '',
      userId:    0,
    );
    state = state.copyWith(incoming: [req], active: req);
  }

  /// Called by IncomingCallScreen when accept API succeeds directly
  void markInCall() {
    state = state.copyWith(inCall: true, isConnecting: false);
  }

  Future<void> decline(int requestId) async {
    try {
      await CallsApi.instance.declineCall(requestId);
    } catch (_) {}
    state = state.copyWith(clearActive: true, clearSession: true);
  }

  Future<void> endCall(int requestId) async {
    try {
      await CallsApi.instance.endCall(requestId);
    } catch (_) {}
    state = state.copyWith(
      inCall: false,
      clearActive: true,
      clearSession: true,
    );
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final incomingCallProvider =
    StateNotifierProvider<IncomingCallNotifier, IncomingCallState>(
  (_) => IncomingCallNotifier(),
);
