import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/api_client.dart';
import '../api/chat_api.dart';
import '../core/constants.dart';
import '../models/message.dart';

// ── State ─────────────────────────────────────────────────────────────────────

class MessageState {
  final List<Message> messages;
  final bool isLoading;
  final bool isSending;
  final String? error;
  final ChatSession? session; // active chat session (null = none)
  final DateTime? sessionSyncedAt;

  const MessageState({
    this.messages = const [],
    this.isLoading = false,
    this.isSending = false,
    this.error,
    this.session,
    this.sessionSyncedAt,
  });

  int get lastId => messages.isEmpty ? 0 : messages.last.id;

  MessageState copyWith({
    List<Message>? messages,
    bool? isLoading,
    bool? isSending,
    String? error,
    bool clearError = false,
    ChatSession? session,
    DateTime? sessionSyncedAt,
    bool clearSession = false,
  }) =>
      MessageState(
        messages: messages ?? this.messages,
        isLoading: isLoading ?? this.isLoading,
        isSending: isSending ?? this.isSending,
        error: clearError ? null : (error ?? this.error),
        session: clearSession ? null : (session ?? this.session),
        sessionSyncedAt: clearSession ? null : (sessionSyncedAt ?? this.sessionSyncedAt),
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class MessageNotifier extends StateNotifier<MessageState> {
  MessageNotifier(this.userId) : super(const MessageState()) {
    _fetchInitial();
  }

  final int userId;
  Timer? _timer;

  Future<void> _fetchInitial() async {
    state = state.copyWith(isLoading: true);
    try {
      final r = await ChatApi.instance.fetchMessagesWithSession(userId: userId);
      state = state.copyWith(
        messages: r.messages,
        isLoading: false,
        session: r.session,
        sessionSyncedAt: DateTime.now(),
        clearSession: r.session == null,
      );
      _markRead();
      _startPolling();
    } catch (e) {
      state = state.copyWith(isLoading: false, error: ApiClient.parseError(e).message);
    }
  }

  void _startPolling() {
    _timer = Timer.periodic(AppConstants.messagePollInterval, (_) => _poll());
  }

  Future<void> _poll() async {
    try {
      final r = await ChatApi.instance.fetchMessagesWithSession(
        userId: userId,
        since: state.lastId,
      );
      final newMsgs = r.messages;
      state = state.copyWith(
        messages: newMsgs.isNotEmpty ? [...state.messages, ...newMsgs] : null,
        session: r.session,
        sessionSyncedAt: DateTime.now(),
        clearSession: r.session == null,
      );
      if (newMsgs.isNotEmpty) _markRead();
    } catch (_) {
      // silent poll failure
    }
  }

  Future<void> _markRead() async {
    try {
      await ChatApi.instance.markRead(userId);
    } catch (_) {}
  }

  Future<void> sendText(String body) async {
    if (body.trim().isEmpty) return;
    state = state.copyWith(isSending: true, clearError: true);
    try {
      final msg = await ChatApi.instance.sendTextMessage(
        userId: userId,
        body: body.trim(),
      );
      state = state.copyWith(
        messages: [...state.messages, msg],
        isSending: false,
      );
    } catch (e) {
      state = state.copyWith(isSending: false, error: ApiClient.parseError(e).message);
    }
  }

  Future<void> sendFile({
    required String filePath,
    required String fileName,
    String? caption,
  }) async {
    state = state.copyWith(isSending: true, clearError: true);
    try {
      final msg = await ChatApi.instance.sendFileMessage(
        userId: userId,
        filePath: filePath,
        fileName: fileName,
        caption: caption,
      );
      state = state.copyWith(
        messages: [...state.messages, msg],
        isSending: false,
      );
    } catch (e) {
      state = state.copyWith(isSending: false, error: ApiClient.parseError(e).message);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// Called by the chat screen after it showed the error once.
  void clearError() {
    if (state.error != null) state = state.copyWith(clearError: true);
  }
}

// ── Provider (family — one instance per userId) ───────────────────────────────

final messageProvider =
    StateNotifierProvider.family<MessageNotifier, MessageState, int>(
  (_, userId) => MessageNotifier(userId),
);
