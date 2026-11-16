import 'dart:typed_data';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../providers/auth_provider.dart';
import '../providers/chat_provider.dart';
import '../providers/calls_provider.dart';
import 'constants.dart';

// ── Background handler ────────────────────────────────────────────────────────
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  final type = message.data['type'] as String?;

  // Auth gate
  const storage = FlutterSecureStorage();
  final jwtToken = await storage.read(key: AppConstants.keyToken);
  if (jwtToken == null) return;

  if (type != 'incoming_call') return;

  final plugin = FlutterLocalNotificationsPlugin();
  await plugin.initialize(const InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  ));

  await plugin.show(
    999,
    '📞 ${message.data['caller_name'] ?? 'Incoming Call'}',
    '${message.data['user_code'] ?? ''}  •  Tap to answer',
    NotificationDetails(
      android: AndroidNotificationDetails(
        'incoming_calls',
        'Incoming Calls',
        importance: Importance.max,
        priority: Priority.max,
        fullScreenIntent: true,
        playSound: true,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([0, 500, 300, 500, 300, 500]),
        ongoing: true,
        autoCancel: false,
        icon: '@mipmap/ic_launcher',
        category: AndroidNotificationCategory.call,
        visibility: NotificationVisibility.public,
        additionalFlags: Int32List.fromList([
          0x00000080, // FLAG_TURN_SCREEN_ON
          0x00800000, // FLAG_SHOW_WHEN_LOCKED
        ]),
      ),
    ),
  );
}

class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  final _messaging          = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();

  static const _callChannel = AndroidNotificationChannel(
    'incoming_calls',
    'Incoming Calls',
    description: 'Incoming audio call notifications',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    showBadge: true,
  );

  static const _msgChannel = AndroidNotificationChannel(
    'messages',
    'Messages',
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
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(_callChannel);
    await androidPlugin?.createNotificationChannel(_msgChannel);

    // 4. Init local notifications
    await _localNotifications.initialize(
      const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      ),
    );

    // 5. Background handler (killed/background state)
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

    // 6. Foreground handler
    FirebaseMessaging.onMessage.listen((msg) => _handle(msg, ref));

    // 7. App opened from notification tap
    FirebaseMessaging.onMessageOpenedApp.listen((msg) => _handle(msg, ref));

    // 8. Terminated state launch
    final initial = await _messaging.getInitialMessage();
    if (initial != null) _handle(initial, ref);

    // 9. Token refresh
    _messaging.onTokenRefresh.listen(
        (t) => ref.read(authProvider.notifier).onFcmTokenRefresh(t));
  }

  // ── Message dispatch ────────────────────────────────────────────────────────

  void _handle(RemoteMessage message, WidgetRef ref) {
    final isAuth = ref.read(isAuthenticatedProvider);
    if (!isAuth) return;

    final type = message.data['type'] as String?;
    switch (type) {
      case 'new_message':
        ref.read(chatListProvider.notifier).fetch(silent: true);
        _showNotification(
          id: 1,
          title: message.notification?.title ??
              message.data['sender_name'] ?? 'New Message',
          body:  message.notification?.body ??
              message.data['body'] ?? 'You have a new message',
          channelId: _msgChannel.id,
        );

      case 'incoming_call':
        // Trigger immediate poll — IncomingCallListener will show the screen
        ref.invalidate(incomingCallProvider);
        // Show notification with vibration
        _showIncomingCallNotification(
          callerName: message.data['caller_name'] ?? 'Unknown',
          userCode:   message.data['user_code']   ?? '',
        );

      default:
        break;
    }
  }

  // ── Notifications ───────────────────────────────────────────────────────────

  void _showIncomingCallNotification({
    required String callerName,
    required String userCode,
  }) {
    _localNotifications.show(
      999,
      '📞 Incoming Audio Call',
      '$callerName  $userCode',
      NotificationDetails(
        android: AndroidNotificationDetails(
          _callChannel.id,
          'Incoming Calls',
          importance: Importance.max,
          priority: Priority.max,
          fullScreenIntent: true,
          playSound: true,
          enableVibration: true,
          vibrationPattern: Int64List.fromList([0, 500, 300, 500, 300, 500]),
          ongoing: true,
          autoCancel: false,
          icon: '@mipmap/ic_launcher',
          category: AndroidNotificationCategory.call,
          visibility: NotificationVisibility.public,
          additionalFlags: Int32List.fromList([
            0x00000080, // FLAG_TURN_SCREEN_ON
            0x00800000, // FLAG_SHOW_WHEN_LOCKED
          ]),
        ),
      ),
    );
  }

  void _showNotification({
    required int id,
    required String title,
    required String body,
    required String channelId,
  }) {
    _localNotifications.show(
      id, title, body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelId == _callChannel.id ? 'Incoming Calls' : 'Messages',
          importance: channelId == _callChannel.id
              ? Importance.max : Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
    );
  }

  /// Cancel ringing notification
  void cancelCallNotification() {
    _localNotifications.cancel(999);
  }

  /// Alias used by incoming_call_screen
  void stopCallService() => cancelCallNotification();
}
