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

  Future<void> registerDevice(String fcmToken) async {
    await _client.post('/register_device.php', {
      'token': fcmToken,
      'platform': 'android',
    });
  }
}
