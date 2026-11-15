import 'api_client.dart';
import '../models/admin.dart';

class AuthApi {
  AuthApi._();
  static final AuthApi instance = AuthApi._();
  final _client = ApiClient.instance;

  Future<({String token, Admin admin})> login({
    required String email,
    required String password,
  }) async {
    final data = await _client.post('/login.php', {
      'email': email,
      'password': password,
    });
    return (
      token: data['token'] as String,
      admin: Admin.fromJson(data['admin'] as Map<String, dynamic>),
    );
  }

  /// Register this device's FCM token so the server can push calls/messages.
  /// Call after every login and on token refresh.
  Future<void> registerDevice(String fcmToken) async {
    await _client.post('/register_device.php', {
      'token': fcmToken,
      'platform': 'android',
    });
  }

  /// Unregister this device's FCM token on logout.
  /// After this call the server will NOT push calls/messages to this device.
  Future<void> unregisterDevice(String fcmToken) async {
    try {
      await _client.post('/unregister_device.php', {
        'token': fcmToken,
      });
    } catch (_) {
      // Best-effort — don't block logout if network fails
    }
  }
}
