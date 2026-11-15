import 'dart:typed_data';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/calls_provider.dart';
import 'constants.dart';

/// MethodChannel to communicate with native Android CallForegroundService.
const _callMethodChannel = MethodChannel('com.astrobhushan.admin/call');

// ── Background handler — MUST be top-level ───────────────────────────────────
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  final type = message.data['type'] as String?;

  // Auth gate
  const storage = FlutterSecureStorage();
  final jwtToken = await storage.read(key: AppConstants.keyToken);
  if (jwtToken == null) return;

  if (type == 'incoming_call') {
    // Start the native foreground service — this shows CallStyle notification
    // and plays ringtone over lock screen (Android 12/14+ compatible)
    try {
      await _callMethodChannel.invokeMethod('startCallService', {
        'caller_name': message.data['caller_name'] ?? '',
        'user_code':   message.data['user_code']   ?? '',
        'request_id':  message.data['request_id']  ?? '',
        'channel':     message.data['channel']     ?? '',
        'kind':        message.data['kind']        ?? 'audio',
      });
    } catch (_) {
      // MethodChannel not available in background isolate on some devices
      // Fall back to flutter_local_notifications fullScreenIntent
      _showFallbackCallNotification(message.data);
    }
  }
}

/// Fallback when MethodChannel is unavailable (truly killed state).
void _showFallbackCallNotification(Map<String, dynamic> data) async {
  final plugin = FlutterLocalNotificationsPlugin();
  const initSettings = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  );
  await plugin.initialize(initSettings);

  await plugin.show(
    999,
    '📞 ${data['caller_name'] ?? 'Incoming Call'}',
    '${data['user_code'] ?? ''}  •  Tap to answer',
    const NotificationDetails(
      android: AndroidNotificationDetails(
        'incoming_calls',
        'Incoming Calls',
        importance: Importance.max,
        priority: Priority.max,
        fullScreenIntent: true,
        playSound: true,
        enableVibration: true,
        ongoing: true,
        autoCancel: false,
        icon: '@mipmap/ic_launcher',
        category: AndroidNotificationCategory.call,
        visibility: AndroidNotificationVisibility.public,
      ),
    ),
  );
}

class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  final _messaging       = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();

  static const _callChannel = AndroidNotificationChannel(
    'incoming_calls', 'Incoming Calls',
    description: 'Incoming audio call notifications',
    importance: Importance.max,
    playSound: false, // ringtone managed by CallForegroundService
    enableVibration: false,
    showBadge: true,
  );

  static const _msgChannel = AndroidNotificationChannel(
    'messages', 'Messages',
    description: 'New chat message notifications',
    importance: Importance.high,
    playSound: true,
  );

  Future<void> init(WidgetRef ref) async {
    // 1. FCM permission
    await _messaging.requestPermission(alert: true, badge: true, sound: true);

    // 2. No FCM auto-display in foreground
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false, badge: true, sound: false,
    );

    // 3. Create Android notification channels
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(_callChannel);
    await androidPlugin?.createNotificationChannel(_msgChannel);

    // 4. Init local notifications
    await _localNotifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
      onDidReceiveNotificationResponse: _onNotificationTap,
    );

    // 5. Background handler
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

    // 6. Foreground message handler
    FirebaseMessaging.onMessage.listen((msg) => _handle(msg, ref));

    // 7. App opened from notification tap
    FirebaseMessaging.onMessageOpenedApp.listen((msg) => _handle(msg, ref));

    // 8. Terminated state launch
    final initial = await _messaging.getInitialMessage();
    if (initial != null) _handle(initial, ref);

    // 9. Token refresh
    _messaging.onTokenRefresh.listen((t) => ref.read(authProvider.notifier).onFcmTokenRefresh(t));

    // 10. Listen for MethodChannel events from native (Accept/Decline button taps)
    _callMethodChannel.setMethodCallHandler((call) async {
      if (call.method == 'onCallAction') {
        final data = Map<String, dynamic>.from(call.arguments as Map);
        _handleNativeCallAction(data, ref);
      }
    });

    // 11. Check pending action (tapped while app was background)
    _checkPendingCallAction(ref);

    // 12. Request USE_FULL_SCREEN_INTENT on Android 14+
    _ensureFullScreenIntentPermission();
  }

  // ── Foreground dispatch ────────────────────────────────────────────────────

  void _handle(RemoteMessage message, WidgetRef ref) {
    final isAuth = ref.read(isAuthenticatedProvider);
    if (!isAuth) return;

    final type = message.data['type'] as String?;
    switch (type) {
      case 'new_message':
        ref.read(chatListProvider.notifier).fetch(silent: true);
        _showNotification(
          id: 1,
          title: message.notification?.title ?? message.data['sender_name'] ?? 'New Message',
          body:  message.notification?.body  ?? message.data['body'] ?? 'You have a new message',
          channelId: _msgChannel.id,
          payload: 'new_message',
        );

      case 'incoming_call':
        ref.invalidate(incomingCallProvider);
        // Start native foreground service for ringtone + CallStyle notification
        _startCallService(message.data);

      default:
        break;
    }
  }

  void _startCallService(Map<String, dynamic> data) {
    _callMethodChannel.invokeMethod('startCallService', {
      'caller_name': data['caller_name'] ?? '',
      'user_code':   data['user_code']   ?? '',
      'request_id':  data['request_id']  ?? '',
      'channel':     data['channel']     ?? '',
      'kind':        data['kind']        ?? 'audio',
    }).catchError((_) {
      // Fall back to flutter_local_notifications if native fails
      _showFallbackCallNotification(data);
    });
  }

  /// Called by IncomingCallScreen Accept/Decline to stop ringtone
  void stopCallService() {
    _callMethodChannel.invokeMethod('stopCallService').catchError((_) {});
    cancelCallNotification();
  }

  // ── Native call action (notification button tap) ──────────────────────────

  void _handleNativeCallAction(Map<String, dynamic> data, WidgetRef ref) {
    final action    = data['action']     as String? ?? '';
    final requestId = data['request_id'] as String? ?? '';
    final intId     = int.tryParse(requestId) ?? 0;

    if (action == 'decline' && intId > 0) {
      ref.read(incomingCallProvider.notifier).decline(intId);
    }
    // 'accept' is handled by CallInvitationActivity → app opens → IncomingCallScreen shows
    // The polling will pick up the active call and IncomingCallListener will push the screen
    if (action == 'accept') {
      ref.invalidate(incomingCallProvider);
    }
  }

  Future<void> _checkPendingCallAction(WidgetRef ref) async {
    try {
      final result = await _callMethodChannel.invokeMethod<Map>('getPendingCallAction');
      if (result != null) {
        _handleNativeCallAction(Map<String, dynamic>.from(result), ref);
      }
    } catch (_) {}
  }

  // ── Notifications ──────────────────────────────────────────────────────────

  void _showNotification({
    required int id, required String title, required String body,
    required String channelId, String? payload,
  }) {
    _localNotifications.show(
      id, title, body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelId == _callChannel.id ? 'Incoming Calls' : 'Messages',
          importance: channelId == _callChannel.id ? Importance.max : Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: payload,
    );
  }

  void _onNotificationTap(NotificationResponse details) {
    // IncomingCallListener handles navigation via incomingCallProvider
  }

  void cancelCallNotification() {
    _localNotifications.cancel(999);
  }

  // ── Android 14+ USE_FULL_SCREEN_INTENT permission ─────────────────────────

  Future<void> _ensureFullScreenIntentPermission() async {
    try {
      final granted = await _callMethodChannel
          .invokeMethod<bool>('checkFullScreenIntentPermission') ?? true;
      if (!granted) {
        // Will prompt user to grant in Settings — non-blocking
        await _callMethodChannel.invokeMethod('requestFullScreenIntentPermission');
      }
    } catch (_) {}
  }
}
