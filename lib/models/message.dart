enum MessageSender { user, astrologer, system }
enum MessageType { text, image, file, call }

class Message {
  final int id;
  final MessageSender sender;
  final MessageType type;
  final String body;
  final String? attachmentUrl;
  final String? attachmentName;
  final String? callKind;
  final DateTime time;

  const Message({
    required this.id,
    required this.sender,
    required this.type,
    required this.body,
    this.attachmentUrl,
    this.attachmentName,
    this.callKind,
    required this.time,
  });

  factory Message.fromJson(Map<String, dynamic> j) {
    final senderStr = j['sender']?.toString() ?? 'user';
    final typeStr   = j['type']?.toString()   ?? 'text';

    return Message(
      id: int.parse(j['id'].toString()),
      sender: switch (senderStr) {
        'astrologer' => MessageSender.astrologer,
        'system'     => MessageSender.system,
        _            => MessageSender.user,
      },
      type: switch (typeStr) {
        'image' => MessageType.image,
        'file'  => MessageType.file,
        'call'  => MessageType.call,
        _       => MessageType.text,
      },
      body: j['body']?.toString() ?? '',
      // 'attachment_url' = admin API, 'attachment' = user/chat API
      attachmentUrl: _resolveUrl(
        j['attachment_url'] as String? ?? j['attachment'] as String?,
      ),
      attachmentName: j['attachment_name'] as String?,
      callKind: j['call_kind'] as String?,
      time: DateTime.tryParse(j['time']?.toString() ?? '') ?? DateTime.now(),
    );
  }

  /// Converts a relative path to a full URL.
  /// /uploads/chat/file.pdf → https://astrobhushan.com/uploads/chat/file.pdf
  static String? _resolveUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    const siteRoot = 'https://astrobhushan.com';
    final path = url.startsWith('/') ? url : '/$url';
    return '$siteRoot$path';
  }
}
