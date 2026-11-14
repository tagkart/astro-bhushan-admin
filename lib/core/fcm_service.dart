import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/auth_api.dart';
import '../providers/chat_provider.dart';
import '../providers/calls_provider.dart';

// Top-level background message handler (must be a top-level function)
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  // No UI work here — just handle data silently
}

class FcmService {
  FcmService._();
  static final FcmService instance = FcmService._();

  final _messaging = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();

  // Android high-priority channel for incoming calls
  static const _callChannel = AndroidNotificationChannel(
    'incoming_calls',
    'Incoming Calls',
    description: 'High priority notifications for incoming audio calls',
    importance: Importance.max,
    playSound: true,
    enableVibration: true,
  );

  // General channel for messages
  static const _msgChannel = AndroidNotificationChannel(
    'messages',
    'Messages',
    description: 'New chat message notifications',
    importance: Importance.high,
    playSound: true,
  );

  Future<void> init(WidgetRef ref) async {
    // 1. Request permission
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // 2. Create Android notification channels
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(_callChannel);
    await androidPlugin?.createNotificationChannel(_msgChannel);

    // 3. Init local notifications
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _localNotifications.initialize(initSettings);

    // 4. Register background handler
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

    // 5. Foreground handler
    FirebaseMessaging.onMessage.listen((msg) => _handle(msg, ref));

    // 6. When app opened from notification
    FirebaseMessaging.onMessageOpenedApp.listen((msg) => _handle(msg, ref));

    // 7. Register FCM token with backend
    await _registerToken();

    // 8. Listen for token refresh
    _messaging.onTokenRefresh.listen((_) => _registerToken());
  }

  Future<void> _registerToken() async {
    try {
      final token = await _messaging.getToken();
      if (token != null) {
        await AuthApi.instance.registerDevice(token);
      }
    } catch (_) {
      // non-fatal
    }
  }

  void _handle(RemoteMessage message, WidgetRef ref) {
    final type = message.data['type'] as String?;

    switch (type) {
      case 'new_message':
        // Refresh chat list silently
        ref.read(chatListProvider.notifier).fetch(silent: true);
        // Show local notification if data has title/body
        _showNotification(
          id: 1,
          title: message.notification?.title ?? 'New message',
          body: message.notification?.body ?? '',
          channelId: _msgChannel.id,
        );

      case 'incoming_call':
        // Poll immediately for incoming call
        ref.invalidate(incomingCallProvider);
        _showNotification(
          id: 2,
          title: message.notification?.title ?? 'Incoming Call',
          body: message.notification?.body ?? '',
          channelId: _callChannel.id,
        );

      // 'call_accepted' and 'call_declined' are user-side only — ignore
      default:
        break;
    }
  }

  void _showNotification({
    required int id,
    required String title,
    required String body,
    required String channelId,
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
    );
  }
}
