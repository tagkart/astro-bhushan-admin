import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/chat_api.dart';
import '../core/constants.dart';
import '../models/chat.dart';

// ── State ─────────────────────────────────────────────────────────────────────

class ChatListState {
  final List<ChatItem> chats;
  final bool isLoading;
  final String? error;
  final String query;

  const ChatListState({
    this.chats = const [],
    this.isLoading = false,
    this.error,
    this.query = '',
  });

  ChatListState copyWith({
    List<ChatItem>? chats,
    bool? isLoading,
    String? error,
    String? query,
    bool clearError = false,
  }) =>
      ChatListState(
        chats: chats ?? this.chats,
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
        query: query ?? this.query,
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class ChatListNotifier extends StateNotifier<ChatListState> {
  ChatListNotifier() : super(const ChatListState()) {
    fetch();
    _startPolling();
  }

  Timer? _timer;

  void _startPolling() {
    _timer = Timer.periodic(AppConstants.chatListPollInterval, (_) => fetch());
  }

  Future<void> fetch({bool silent = false}) async {
    if (!silent) state = state.copyWith(isLoading: true, clearError: true);
    try {
      final chats = await ChatApi.instance.fetchChats(
        query: state.query.isEmpty ? null : state.query,
      );
      state = state.copyWith(chats: chats, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  void search(String q) {
    state = state.copyWith(query: q);
    fetch();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

final chatListProvider =
    StateNotifierProvider<ChatListNotifier, ChatListState>(
  (_) => ChatListNotifier(),
);
