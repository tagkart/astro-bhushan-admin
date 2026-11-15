class IncomingCallRequest {
  final int requestId;
  final String channel;
  final int userId;
  final String name;
  final String userCode;
  final String kind;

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
        channel:   j['channel']   as String? ?? j['room_id'] as String? ?? '',
        userId:    int.parse(j['user_id'].toString()),
        name:      j['name']      as String? ?? '',
        userCode:  j['user_code'] as String? ?? '',
        kind:      j['kind']      as String? ?? 'audio',
      );
}

/// Holds ZEGOCLOUD session credentials returned by accept API.
class ZegoSession {
  final String roomId;
  final int    appId;
  final String token;
  final String userId;
  final int    sessionId;
  final String userName;

  const ZegoSession({
    required this.roomId,
    required this.appId,
    required this.token,
    required this.userId,
    required this.sessionId,
    required this.userName,
  });

  /// Backward-compat alias
  String get channel => roomId;

  factory ZegoSession.fromJson(Map<String, dynamic> j) => ZegoSession(
        roomId:    j['room_id']    as String? ??
                   j['channel']   as String? ?? '',
        appId:     int.tryParse(j['app_id']?.toString() ?? '') ?? 1296784952,
        token:     j['token']     as String? ?? '',
        userId:    j['user_id']   as String? ?? 'admin',
        sessionId: int.tryParse(j['session_id']?.toString() ?? '') ?? 0,
        userName:  j['user_name'] as String? ?? '',
      );
}

// Backward-compat alias so existing references compile without changes
typedef AgoraSession = ZegoSession;
