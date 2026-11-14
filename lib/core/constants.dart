class AppConstants {
  AppConstants._();

  // --- API ---
  static const String baseUrl = 'https://astrobhushan.com/api/admin';
  // For LAN testing, comment the line above and uncomment below:
  // static const String baseUrl = 'http://192.168.1.100/astrobhusan/api/admin';

  // --- Polling intervals ---
  static const Duration chatListPollInterval = Duration(seconds: 10);
  static const Duration messagePollInterval = Duration(seconds: 4);
  static const Duration incomingCallPollInterval = Duration(seconds: 4);

  // --- Secure storage keys ---
  static const String keyToken = 'jwt_token';
  static const String keyAdminId = 'admin_id';
  static const String keyAdminName = 'admin_name';
  static const String keyAdminEmail = 'admin_email';

  // --- FCM ---
  static const String fcmPlatform = 'android';

  // --- Agora ---
  // App ID is used as fallback only. The primary source is the API response
  // from POST /calls_rtc.php?action=accept (field: app_id).
  // App Certificate lives SERVER-SIDE only (PHP) — never put it in app code.
  static const String agoraAppId = 'd1efdabe3cae4a67ba5623dc8e3543b3';
}
