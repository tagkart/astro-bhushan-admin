class CallRecord {
  final int id;
  final int userId;
  final String userCode;
  final String name;
  final String type; // 'chat' | 'audio'
  final int billedMinutes;
  final double totalCharged;
  final String status;
  final DateTime startedAt;

  const CallRecord({
    required this.id,
    required this.userId,
    required this.userCode,
    required this.name,
    required this.type,
    required this.billedMinutes,
    required this.totalCharged,
    required this.status,
    required this.startedAt,
  });

  factory CallRecord.fromJson(Map<String, dynamic> j) => CallRecord(
        id: int.parse(j['id'].toString()),
        userId: int.parse(j['user_id'].toString()),
        userCode: j['user_code'] as String? ?? '',
        name: j['name'] as String? ?? '',
        type: j['type'] as String? ?? '',
        billedMinutes: int.tryParse(j['billed_minutes'].toString()) ?? 0,
        totalCharged: double.tryParse(j['total_charged'].toString()) ?? 0.0,
        status: j['status'] as String? ?? '',
        startedAt: DateTime.tryParse(j['started_at']?.toString() ?? '') ?? DateTime.now(),
      );
}

class CallsPage {
  final List<CallRecord> calls;
  final int total;
  final int page;

  const CallsPage({
    required this.calls,
    required this.total,
    required this.page,
  });

  factory CallsPage.fromJson(Map<String, dynamic> j) => CallsPage(
        calls: (j['calls'] as List<dynamic>)
            .map((e) => CallRecord.fromJson(e as Map<String, dynamic>))
            .toList(),
        total: int.tryParse(j['total'].toString()) ?? 0,
        page: int.tryParse(j['page'].toString()) ?? 1,
      );
}
