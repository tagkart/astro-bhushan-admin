class IncomingCallRequest {
  final int requestId;
  final String channel;
  final int userId;
  final String name;
  final String userCode;
  final String kind; // 'audio' | 'video'

  const IncomingCallRequest({
    required this.requestId,
    required this.channel,
    required this.userId,
    required this.name,
    required this.userCode,
    required this.kind,
  });

  factory IncomingCallRequest.fromJson(Map<String, dynamic> j) =>
      IncomingCallRequest(
        requestId: int.parse(j['request_id'].toString()),
        channel: j['channel'] as String? ?? '',
        userId: int.parse(j['user_id'].toString()),
        name: j['name'] as String? ?? '',
        userCode: j['user_code'] as String? ?? '',
        kind: j['kind'] as String? ?? 'audio',
      );
}

class AgoraSession {
  final String channel;
  final String appId;
  final String token;
  final int uid;
  final int sessionId;
  final String userName;

  const AgoraSession({
    required this.channel,
    required this.appId,
    required this.token,
    required this.uid,
    required this.sessionId,
    required this.userName,
  });

  factory AgoraSession.fromJson(Map<String, dynamic> j) => AgoraSession(
        channel: j['channel'] as String,
        appId: j['app_id'] as String,
        token: j['token'] as String,
        uid: int.parse(j['uid'].toString()),
        sessionId: int.parse(j['session_id'].toString()),
        userName: j['user_name'] as String? ?? '',
      );
}
