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

// ── Background handler — MUST be top-level ───────────────────────────────────
// Called when app is killed or in background.
// IMPORTANT: We check the JWT token in secure storage — if the admin is
// logged out there will be no token, so we silently drop the notification.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundHandler(RemoteMessage message) async {
  final type = message.data['type'] as String?;

  // Auth gate — do not show call notifications to logged-out devices.
  // Even if the token is still on the server (edge case during logout race),
  // the app will not display the UI.
  const storage = FlutterSecureStorage();
  final jwtToken = await storage.read(key: AppConstants.keyToken);
  if (jwtToken == null) return; // not logged in — drop silently

  // Only incoming_call needs a manual notification in background.
  // new_message is shown automatically by FCM when a notification block exists.
  if (type != 'incoming_call') return;

  final plugin = FlutterLocalNotificationsPlugin();
  const initSettings = InitializationSettings(
    android: AndroidInitializationSettings('@mipmap/ic_launcher'),
  );
  await plugin.initialize(initSettings);

  await plugin.show(
    999,
    '📞 ${message.data['caller_name'] ?? 'Incoming Call'}',
    '${message.data['user_code'] ?? ''}  •  Tap to answer',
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

  final _messaging = FirebaseMessaging.instance;
  final _localNotifications = FlutterLocalNotificationsPlugin();

  // Incoming call channel — full screen intent, max importance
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

  Future<void> init(WidgetRef ref) async {
    // 1. Request notification permission (Android 13+)
    await _messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    // 2. Disable FCM auto-display in foreground — we show our own notifications
    await _messaging.setForegroundNotificationPresentationOptions(
      alert: false,
      badge: true,
      sound: false,
    );

    // 3. Create Android notification channels
    final androidPlugin = _localNotifications
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidPlugin?.createNotificationChannel(_callChannel);
    await androidPlugin?.createNotificationChannel(_msgChannel);

    // 4. Init flutter_local_notifications
    const initSettings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    );
    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        _onNotificationTap(details.payload);
      },
    );

    // 5. Register background handler (killed / background)
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundHandler);

    // 6. Foreground message handler
    FirebaseMessaging.onMessage.listen((msg) => _handle(msg, ref));

    // 7. App opened from notification (background → foreground tap)
    FirebaseMessaging.onMessageOpenedApp.listen((msg) => _handle(msg, ref));

    // 8. App opened from terminated state via notification tap
    final initial = await _messaging.getInitialMessage();
    if (initial != null) _handle(initial, ref);

    // 9. Token refresh — only re-register if admin is logged in
    _messaging.onTokenRefresh.listen((newToken) {
      ref.read(authProvider.notifier).onFcmTokenRefresh(newToken);
    });

    // Note: initial registration is done in auth_provider.login()
    // We do NOT register here unconditionally — that would allow
    // a logged-out device to keep receiving notifications.
  }

  // ── Message dispatch ────────────────────────────────────────────────────────

  void _handle(RemoteMessage message, WidgetRef ref) {
    // Auth gate in foreground — if not logged in, ignore
    final isAuth = ref.read(isAuthenticatedProvider);
    if (!isAuth) return;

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
        ref.invalidate(incomingCallProvider);
        _showIncomingCallNotification(
          callerName: message.data['caller_name'] ?? 'Unknown',
          userCode: message.data['user_code'] ?? '',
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
          ongoing: true,
          autoCancel: false,
          icon: '@mipmap/ic_launcher',
          category: AndroidNotificationCategory.call,
          visibility: NotificationVisibility.public,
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
    // IncomingCallListener watches incomingCallProvider — no extra navigation needed
  }

  /// Cancel the ringing call notification (after accept or decline).
  void cancelCallNotification() {
    _localNotifications.cancel(999);
  }
}
