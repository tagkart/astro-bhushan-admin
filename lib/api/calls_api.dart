import 'api_client.dart';
import '../models/call.dart';
import '../models/call_rtc.dart';

class CallsApi {
  CallsApi._();
  static final CallsApi instance = CallsApi._();
  final _client = ApiClient.instance;

  Future<CallsPage> fetchCalls({
    int page = 1,
    int limit = 50,
    String status = '',
    String query = '',
  }) async {
    final params = <String, dynamic>{'page': page, 'limit': limit};
    if (status.isNotEmpty) params['status'] = status;
    if (query.isNotEmpty) params['q'] = query;

    final data = await _client.get('/calls.php', queryParameters: params);
    return CallsPage.fromJson(data);
  }

  // ── RTC (Agora) ──────────────────────────────────────────────────────────

  Future<List<IncomingCallRequest>> fetchIncoming() async {
    final data = await _client.get(
      '/calls_rtc.php',
      queryParameters: {'action': 'incoming'},
    );
    final list = data['calls'] as List<dynamic>;
    return list
        .map((e) => IncomingCallRequest.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<AgoraSession> acceptCall(int requestId) async {
    final data = await _client.post('/calls_rtc.php', {
      'action': 'accept',
      'request_id': requestId,
    });
    return AgoraSession.fromJson(data);
  }

  Future<void> declineCall(int requestId) async {
    await _client.post('/calls_rtc.php', {
      'action': 'decline',
      'request_id': requestId,
    });
  }

  Future<void> endCall(int requestId) async {
    await _client.post('/calls_rtc.php', {
      'action': 'end',
      'request_id': requestId,
    });
  }
}
