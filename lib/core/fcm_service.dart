import 'dart:isolate';
import 'dart:typed_data';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/auth_api.dart';
import '../providers/chat_provider.dart';
import '../providers/calls_provider.dart';

// ── Background handler — MUST be top-level ───────────────────────────────────
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // Show local notification for background incoming_call and new_message
  final type = message.data['type'] as String?;
  final plugin = FlutterLocalNotificationsPlugin();

  const initSettings = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  );
  await plugin.initialize(initSettings);

  if (type == 'incoming_call') {
    await plugin.show(
      999,
      message.data['caller_name'] ?? 'Incoming Call',
      'Tap to answer',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'incoming_calls',
          'Incoming Calls',
          importance: Importance.max,
          priority: Priority.max,
          fullScreenIntent: true,
          playSound: true,
          enableVibration: true,
          icon: '@mipmap/ic_launcher',
          category: AndroidNotificationCategory.call,
        ),
      ),
    );
  } else if (type == 'new_message') {
    await plugin.show(
      998,
      message.notification?.title ?? 'New Message',
      message.notification?.body ?? message.data['body'] ?? '',
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'messages',
          'Messages',
          importance: Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
    );
  }
}

class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  final _messaging = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();

  // Incoming call channel — full screen intent
  static const _callChannel = AndroidNotificationChannel(
    'incoming_calls',
    'Incoming Calls',
    description: 'High priority notifications for incoming audio calls',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
    showBadge: true,
  );

  // Message channel
  static const _msgChannel = AndroidNotificationChannel(
    'messages',
    'Messages',
    description: 'New chat message notifications',
    importance: Importance.high,
    playSound: true,
  );

  // Navigator key — needed to push IncomingCallScreen from background/terminated
  static GlobalKey<NavigatorState>? navigatorKey;

  Future<void> init(WidgetRef ref) async {
    // 1. Request permission
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // 2. Show notifications even when app is in foreground
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    // 3. Create Android channels
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(_callChannel);
    await androidPlugin?.createNotificationChannel(_msgChannel);

    // 4. Init local notifications
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        // Tap on notification — handle navigation
        _onNotificationTap(details.payload);
      },
    );

    // 5. Background handler
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

    // 6. Foreground message handler
    FirebaseMessaging.onMessage.listen((msg) => _handle(msg, ref));

    // 7. App opened from notification (background → foreground)
    FirebaseMessaging.onMessageOpenedApp.listen((msg) => _handle(msg, ref));

    // 8. App opened from terminated state via notification
    final initial = await _messaging.getInitialMessage();
    if (initial != null) {
      _handle(initial, ref);
    }

    // 9. Register FCM token
    await _registerToken();
    _messaging.onTokenRefresh.listen((_) => _registerToken());
  }

  Future<void> _registerToken() async {
    try {
      final token = await _messaging.getToken();
      if (token != null) {
        await AuthApi.instance.registerDevice(token);
      }
    } catch (_) {}
  }

  void _handle(RemoteMessage message, WidgetRef ref) {
    final type = message.data['type'] as String?;

    switch (type) {
      case 'new_message':
        ref.read(chatListProvider.notifier).fetch(silent: true);
        _showNotification(
          id: 1,
          title: message.notification?.title ??
              message.data['sender_name'] ??
              'New Message',
          body: message.notification?.body ??
              message.data['body'] ??
              'You have a new message',
          channelId: _msgChannel.id,
          payload: 'new_message',
        );

      case 'incoming_call':
        // Refresh provider — IncomingCallListener will show the screen
        ref.invalidate(incomingCallProvider);
        _showIncomingCallNotification(
          callerName: message.data['caller_name'] ?? 'Unknown',
          userCode: message.data['user_code'] ?? '',
        );

      default:
        break;
    }
  }

  // Full-screen intent notification for incoming call (WhatsApp-style)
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
          ongoing: true,
          autoCancel: false,
          icon: '@mipmap/ic_launcher',
          category: AndroidNotificationCategory.call,
          visibility: NotificationVisibility.public, // show on lock screen
          additionalFlags: Int32List.fromList([
            0x00000080, // FLAG_TURN_SCREEN_ON
            0x00800000, // FLAG_SHOW_WHEN_LOCKED
          ]),
          actions: [
            const AndroidNotificationAction(
              'decline',
              '❌ Decline',
              cancelNotification: true,
              showsUserInterface: false,
            ),
            const AndroidNotificationAction(
              'accept',
              '✅ Accept',
              cancelNotification: true,
              showsUserInterface: true,
            ),
          ],
        ),
      ),
      payload: 'incoming_call',
    );
  }

  void _showNotification({
    required int id,
    required String title,
    required String body,
    required String channelId,
    String? payload,
  }) {
    _localNotifications.show(
      id,
      title,
      body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelId == _callChannel.id ? 'Incoming Calls' : 'Messages',
          importance: channelId == _callChannel.id
              ? Importance.max
              : Importance.high,
          priority: Priority.high,
          icon: '@mipmap/ic_launcher',
        ),
      ),
      payload: payload,
    );
  }

  void _onNotificationTap(String? payload) {
    // Handle notification tap — navigate to relevant screen
    if (payload == 'incoming_call') {
      // IncomingCallListener will handle this via provider
    }
  }

  // Cancel the incoming call notification (call accepted/declined)
  void cancelCallNotification() {
    _localNotifications.cancel(999);
  }
}
