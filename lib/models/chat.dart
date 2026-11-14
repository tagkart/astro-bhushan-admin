class ChatItem {
  final int userId;
  final String userCode;
  final String name;
  final String email;
  final String phone;
  final double walletBalance;
  final String lastMessage;
  final int unread;
  final DateTime lastAt;

  const ChatItem({
    required this.userId,
    required this.userCode,
    required this.name,
    required this.email,
    required this.phone,
    required this.walletBalance,
    required this.lastMessage,
    required this.unread,
    required this.lastAt,
  });

  factory ChatItem.fromJson(Map<String, dynamic> j) => ChatItem(
        userId: int.parse(j['user_id'].toString()),
        userCode: j['user_code'] as String? ?? '',
        name: j['name'] as String? ?? '',
        email: j['email'] as String? ?? '',
        phone: j['phone'] as String? ?? '',
        walletBalance: double.tryParse(j['wallet_balance'].toString()) ?? 0.0,
        lastMessage: j['last_message'] as String? ?? '',
        unread: int.tryParse(j['unread'].toString()) ?? 0,
        lastAt: DateTime.tryParse(j['last_at']?.toString() ?? '') ?? DateTime.now(),
      );
}
