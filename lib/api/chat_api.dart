import 'package:dio/dio.dart';
import 'package:dio/dio.dart';
import 'api_client.dart';
import '../core/exceptions.dart';
import '../models/chat.dart';
import '../models/message.dart';

class ChatApi {
  ChatApi._();
  static final ChatApi instance = ChatApi._();
  final _client = ApiClient.instance;

  Future<List<ChatItem>> fetchChats({String? query}) async {
    final data = await _client.get(
      '/chats.php',
      queryParameters: query != null && query.isNotEmpty ? {'q': query} : null,
    );
    final list = data['chats'] as List<dynamic>;
    return list.map((e) => ChatItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<Message>> fetchMessages({
    required int userId,
    int since = 0,
  }) async {
    final data = await _client.get(
      '/messages.php',
      queryParameters: {'uid': userId, 'since': since},
    );
    final list = data['messages'] as List<dynamic>;
    return list.map((e) => Message.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<Message> sendTextMessage({
    required int userId,
    required String body,
  }) async {
    final data = await _client.post('/messages.php', {
      'action': 'send',
      'uid': userId,
      'body': body,
    });
    return Message.fromJson(data['message'] as Map<String, dynamic>);
  }

  Future<Message> sendFileMessage({
    required int userId,
    required String filePath,
    required String fileName,
    String? caption,
  }) async {
    final formData = FormData.fromMap({
      'action':     'upload',
      'uid':        userId.toString(), // string in form-data
      if (caption != null && caption.isNotEmpty) 'body': caption,
      'attachment': await MultipartFile.fromFile(filePath, filename: fileName),
    });
    final data = await _client.postMultipart('/messages.php', formData);
    // Server returns { ok: true, message: {...} }
    final msgData = data['message'] as Map<String, dynamic>?;
    if (msgData == null) {
      throw ApiException('Server returned no message data');
    }
    return Message.fromJson(msgData);
  }

  Future<void> markRead(int userId) async {
    await _client.post('/messages.php', {
      'action': 'read',
      'uid': userId,
    });
  }

  Future<void> endChat(int userId) async {
    await _client.post('/messages.php', {
      'action': 'end_chat',
      'uid': userId,
    });
  }
}
