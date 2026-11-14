import 'api_client.dart';
import '../models/settings.dart';

class SettingsApi {
  SettingsApi._();
  static final SettingsApi instance = SettingsApi._();
  final _client = ApiClient.instance;

  Future<AstrologerSettings> fetchSettings() async {
    final data = await _client.get('/settings.php');
    return AstrologerSettings.fromJson(data);
  }

  Future<AstrologerSettings> updateSettings(Map<String, dynamic> body) async {
    final data = await _client.post('/settings.php', body);
    return AstrologerSettings.fromJson(data);
  }
}
