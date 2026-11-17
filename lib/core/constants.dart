class AppConstants {
  AppConstants._();

  // --- API ---
  static const String baseUrl = 'https://astrobhushan.com/api/admin';
  // For LAN testing, comment the line above and uncomment below:
  // static const String baseUrl = 'http://192.168.1.100/astrobhusan/api/admin';

  // Page the hidden WebView loads to run the ZEGO web call engine
  static const String webCallPageUrl = 'https://astrobhushan.com/app_call.html';

  // --- Polling intervals ---
  static const Duration chatListPollInterval = Duration(seconds: 10);
  static const Duration messagePollInterval = Duration(seconds: 4);
  static const Duration incomingCallPollInterval = Duration(seconds: 4);

  // --- Secure storage keys ---
  static const String keyToken      = 'jwt_token';
  static const String keyAdminId    = 'admin_id';
  static const String keyAdminName  = 'admin_name';
  static const String keyAdminEmail = 'admin_email';
  static const String keyFcmToken   = 'fcm_device_token';

  // --- FCM ---
  static const String fcmPlatform = 'android';

  // --- ZEGOCLOUD ---
  static const int    zegoAppId   = 1296784952;
  static const String zegoAppSign = '7f7f13b197eb765a6ab68e2e9c984535c17f68f0550ae796dcc578b1338852a6';
  // Note: ServerSecret lives SERVER-SIDE only — never add here.
}
