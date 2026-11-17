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
  }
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

    if (event is CallEventActionCallIncoming) {
      // Callkit notification shown — do NOT trigger Flutter screen here
      // Flutter IncomingCallScreen only shows when user taps Accept
      debugPrint('[Callkit] incoming call shown by callkit');

    } else if (event is CallEventActionCallAccept) {
      // User tapped Accept on the callkit notification
      // Call accept API directly — this gets ZEGO token so call can connect
      final extra = event.callKitParams.extra;
      final reqId  = int.tryParse(extra?['request_id']?.toString()  ?? '0') ?? 0;
      final name   = extra?['caller_name']?.toString() ?? '';
      final code   = extra?['user_code']?.toString()   ?? '';
      final kind   = extra?['kind']?.toString()        ?? 'audio';
      if (reqId > 0) {
        ref.read(incomingCallProvider.notifier).acceptFromCallkit(
          reqId, name, code, kind,
        );
      }

    } else if (event is CallEventActionCallDecline) {
      // User tapped Decline — read request_id from extra and decline via API
      final extra = event.callKitParams.extra;
      final reqId = int.tryParse(
          extra?['request_id']?.toString() ?? '0') ?? 0;
      if (reqId > 0) {
        ref.read(incomingCallProvider.notifier).decline(reqId);
      }

    } else if (event is CallEventActionCallTimeout) {
      // Call timed out / missed — only carries a string id in this version
      debugPrint('[Callkit] call timeout, id: ${event.id}');

    } else if (event is CallEventActionCallEnded) {
      // Call ended externally
      final extra = event.callKitParams.extra;
      final reqId = int.tryParse(
          extra?['request_id']?.toString() ?? '0') ?? 0;
      if (reqId > 0) {
        ref.read(incomingCallProvider.notifier).endCall(reqId);
      }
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
        _showCallkitIncoming(message.data).then((_) {
          ref.invalidate(incomingCallProvider);
        });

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

  // ── Callkit lifecycle helpers ─────────────────────────────────────────────

  Future<void> endCallkitCall(String callUUID) async {
    try { await FlutterCallkitIncoming.endCall(callUUID); } catch (_) {}
  }

  Future<void> endAllCallkitCalls() async {
    try { await FlutterCallkitIncoming.endAllCalls(); } catch (_) {}
  }

  void cancelCallNotification() {
    _localNotifications.cancel(999);
    endAllCallkitCalls();
  }

  void stopCallService() => cancelCallNotification();
}
