import 'package:dio/dio.dart';
import 'api_client.dart';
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
      'action': 'upload',
      'uid': userId,
      if (caption != null) 'body': caption,
      'attachment': await MultipartFile.fromFile(filePath, filename: fileName),
    });
    final data = await _client.postMultipart('/messages.php', formData);
    return Message.fromJson(data['message'] as Map<String, dynamic>);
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
