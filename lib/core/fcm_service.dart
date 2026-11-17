import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:uuid/uuid.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/calls_provider.dart';
import 'constants.dart';

// ── Background handler — MUST be top-level ───────────────────────────────────
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  final type = message.data['type'] as String?;

  // Auth gate — if not logged in, drop silently
  const storage = FlutterSecureStorage();
  final jwtToken = await storage.read(key: AppConstants.keyToken);
  if (jwtToken == null) return;

  if (type == 'incoming_call') {
    await _showCallkitIncoming(message.data);
  } else if (type == 'call_cancelled') {
    await _stopRinging(message.data);
  }
}

/// Caller hung up before the admin answered -> remove the ringing callkit
/// screen. The callkit id is the request id (see _showCallkitIncoming).
Future<void> _stopRinging(Map<String, dynamic> data) async {
  final requestId = data['request_id']?.toString() ?? '';
  if (requestId.isEmpty) return;
  try {
    await FlutterCallkitIncoming.endCall(requestId);
  } catch (_) {}
}

/// Show WhatsApp-style full-screen incoming call notification.
/// Uses flutter_callkit_incoming v3.1.6 API.
Future<void> _showCallkitIncoming(Map<String, dynamic> data) async {
  final callerName = data['caller_name'] as String? ?? 'Unknown';
  final userCode   = data['user_code']   as String? ?? '';
  final requestId  = data['request_id']  as String? ?? '';
  final kind       = data['kind']        as String? ?? 'audio';

  final callUUID = requestId.isNotEmpty ? requestId : const Uuid().v4();

  final params = CallKitParams(
    id:          callUUID,
    nameCaller:  callerName,
    appName:     'Astro Bhushan',
    avatar:      null,
    handle:      userCode,
    type:        kind == 'video' ? 1 : 0,   // 0 = audio, 1 = video
    duration:    60000,                     // 60 s timeout
    extra: <String, dynamic>{
      'request_id':  requestId,
      'caller_name': callerName,
      'user_code':   userCode,
      'kind':        kind,
    },
    headers: <String, dynamic>{'platform': 'android'},
    missedCallNotification: const NotificationParams(
      showNotification: true,
      isShowCallback:   false,
      subtitle:         'Missed call',
      callbackText:     'Call back',
    ),
    // After Accept: ongoing-call notification with a Hang Up action.
    // Hang Up there -> ENDED event -> onCallkitEnded -> call ends both sides.
    callingNotification: const NotificationParams(
      showNotification: true,
      isShowCallback:   true,
      subtitle:         'Call in progress',
      callbackText:     'Hang Up',
    ),
    android: const AndroidParams(
      isCustomNotification:                true,
      isShowLogo:                          false,
      ringtonePath:                        'system_ringtone_default',
      backgroundColor:                     '#8B0D1A',
      actionColor:                         '#4CAF50',
      textColor:                           '#FFFFFF',
      isShowCallID:                        false,
      textAccept:                          'Accept',
      textDecline:                         'Decline',
      incomingCallNotificationChannelName: 'Incoming Calls',
      missedCallNotificationChannelName:   'Missed Calls',
    ),
  );

  await FlutterCallkitIncoming.showCallkitIncoming(params);
}

class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  final _messaging          = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();

  static const _msgChannel = AndroidNotificationChannel(
    'messages',
    'Messages',
    description: 'New chat message notifications',
    importance:  Importance.high,
    playSound:   true,
  );

  Future<void> init(WidgetRef ref) async {
    // 1. FCM permission
    await _messaging.requestPermission(alert: true, badge: true, sound: true);

    // 2. No FCM auto-display in foreground
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false, badge: true, sound: false,
    );

    // 3. Create message notification channel
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(_msgChannel);

    // 4. Init local notifications (for messages only)
    await _localNotifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );

    // 5. Register background handler
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

    // 6. Foreground message handler
    FirebaseMessaging.onMessage.listen((msg) => _handle(msg, ref));

    // 7. App opened from notification tap
    FirebaseMessaging.onMessageOpenedApp.listen((msg) => _handle(msg, ref));

    // 8. Terminated state launch
    final initial = await _messaging.getInitialMessage();
    if (initial != null) _handle(initial, ref);

    // 9. Token refresh
    _messaging.onTokenRefresh.listen(
        (t) => ref.read(authProvider.notifier).onFcmTokenRefresh(t));

    // 10. Listen for callkit events (Accept / Decline from notification)
    // flutter_callkit_incoming v2.5+ uses sealed CallEvent subclasses.
    FlutterCallkitIncoming.onEvent.listen((event) {
      _handleCallkitEvent(event, ref);
    });
  }

  // ── Callkit event handler ─────────────────────────────────────────────────
  // flutter_callkit_incoming >= 2.5.0 replaced the old Event enum with
  // sealed subclasses. We pattern-match with `is` — no Event.xxx references.

  void _handleCallkitEvent(CallEvent? event, WidgetRef ref) {
    if (event == null) return;
    debugPrint('[Callkit] event: ${event.eventName}');

    final calls = ref.read(incomingCallProvider.notifier);

    if (event is CallEventActionCallAccept) {
      // Admin tapped Accept on the callkit screen -> connect the call.
      // No Flutter ringing screen: callkit already showed one.
      _acceptParams(event.callKitParams, ref);

    } else if (event is CallEventActionCallDecline) {
      // Admin rejected the ringing call (or the echo of our own endCall on a
      // call that never connected — declining again is harmless).
      final reqId = _requestIdOf(event.callKitParams);
      if (reqId > 0) calls.declineFromCallkit(reqId);

    } else if (event is CallEventActionCallEnded) {
      // Hang Up on the ongoing-call notification. Also fires as an echo of
      // our own endCall(); onCallkitEnded ignores that case.
      final reqId = _requestIdOf(event.callKitParams);
      if (reqId > 0) calls.onCallkitEnded(reqId);

    } else if (event is CallEventActionCallTimeout) {
      debugPrint('[Callkit] call timeout (missed), id: ${event.id}');
    }
  }

  int _requestIdOf(CallKitParams p) {
    final fromExtra = p.extra?['request_id']?.toString();
    return int.tryParse(fromExtra ?? '') ?? int.tryParse(p.id) ?? 0;
  }

  void _acceptParams(CallKitParams p, WidgetRef ref,
      {bool fromRecovery = false}) {
    final reqId = _requestIdOf(p);
    if (reqId <= 0) return;
    final extra = p.extra;
    ref.read(incomingCallProvider.notifier).acceptFromCallkit(
          requestId: reqId,
          callkitId: p.id,
          name: extra?['caller_name']?.toString() ?? p.nameCaller ?? '',
          userCode: extra?['user_code']?.toString() ?? p.handle ?? '',
          kind: extra?['kind']?.toString() ?? 'audio',
          fromRecovery: fromRecovery,
        );
  }

  /// When the app was killed, the Accept tap can launch the app before our
  /// event listener exists, so the ACCEPT event is lost. Callkit still keeps
  /// the call marked as accepted — pick it up from there.
  ///
  /// Callkit can also hold stale accepted entries from old calls. Only the
  /// newest accepted call is picked up; older ones are removed, and a 404
  /// from the server for it is handled silently (fromRecovery).
  Future<void> recoverAcceptedCalls(WidgetRef ref) async {
    try {
      final active = await FlutterCallkitIncoming.activeCalls();
      final accepted = active.where((p) => p.isAccepted).toList()
        ..sort((a, b) => _requestIdOf(b).compareTo(_requestIdOf(a)));
      if (accepted.isEmpty) return;
      final current = ref.read(incomingCallProvider).active?.requestId;
      for (final stale in accepted.skip(1)) {
        if (_requestIdOf(stale) == current) continue; // never end the live one
        debugPrint('[Callkit] removing stale accepted call ${stale.id}');
        try { await FlutterCallkitIncoming.endCall(stale.id); } catch (_) {}
      }
      _acceptParams(accepted.first, ref, fromRecovery: true);
    } catch (e) {
      debugPrint('[Callkit] recoverAcceptedCalls error: $e');
    }
  }

  // ── Message dispatch ───────────────────────────────────────────────────────

  void _handle(RemoteMessage message, WidgetRef ref) {
    final isAuth = ref.read(isAuthenticatedProvider);
    if (!isAuth) return;

    final type = message.data['type'] as String?;
    switch (type) {
      case 'new_message':
        ref.read(chatListProvider.notifier).fetch(silent: true);
        _showNotification(
          id:        1,
          title:     message.notification?.title
                     ?? message.data['sender_name']
                     ?? 'New Message',
          body:      message.notification?.body
                     ?? message.data['body']
                     ?? 'You have a new message',
          channelId: _msgChannel.id,
        );

      case 'incoming_call':
        // Never reset the call provider here: it would wipe a live call.
        if (!ref.read(incomingCallProvider).hasCall) {
          _showCallkitIncoming(message.data);
        }

      case 'call_cancelled':
        // Only for a call that is still ringing. If the admin already
        // accepted it, the live-call flow handles the hang-up itself.
        final reqId = int.tryParse(message.data['request_id']?.toString() ?? '');
        if (ref.read(incomingCallProvider).active?.requestId != reqId) {
          _stopRinging(message.data);
        }

      default:
        break;
    }
  }

  // ── Local notification helper (messages only) ─────────────────────────────

  void _showNotification({
    required int    id,
    required String title,
    required String body,
    required String channelId,
  }) {
    _localNotifications.show(
      id, title, body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId, 'Messages',
          importance: Importance.high,
          priority:   Priority.high,
          icon:       '@mipmap/ic_launcher',
        ),
      ),
    );
  }

}
