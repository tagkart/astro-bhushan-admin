import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../models/chat.dart';
import '../../providers/chat_provider.dart';
import '../../providers/settings_provider.dart';
import '../../widgets/chat_tile.dart';
import '../../widgets/online_badge.dart';

class ChatListScreen extends ConsumerStatefulWidget {
  const ChatListScreen({super.key});

  @override
  ConsumerState<ChatListScreen> createState() => _ChatListScreenState();
}

class _ChatListScreenState extends ConsumerState<ChatListScreen> {
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final chatState = ref.watch(chatListProvider);
    final settingsState = ref.watch(settingsProvider);
    final isOnline = settingsState.settings?.astrologerOnline ?? false;

    return Column(
      children: [
        // ── AppBar ────────────────────────────────────────────────────
        AppBar(
          title: const Text('Chats'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Row(
                children: [
                  OnlineBadge(isOnline: isOnline, size: 12),
                  const SizedBox(width: 6),
                  Text(
                    isOnline ? 'Online' : 'Offline',
                    style: AppTextStyles.bodySmall.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),

        // ── Search bar ────────────────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            controller: _searchCtrl,
            onChanged: (v) =>
                ref.read(chatListProvider.notifier).search(v.trim()),
            decoration: InputDecoration(
              hintText: 'Search by name or email…',
              prefixIcon: const Icon(Icons.search, color: AppColors.textSecondary),
              suffixIcon: _searchCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _searchCtrl.clear();
                        ref.read(chatListProvider.notifier).search('');
                      },
                    )
                  : null,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            ),
          ),
        ),

        // ── List ──────────────────────────────────────────────────────
        Expanded(
          child: RefreshIndicator(
            color: AppColors.primary,
            onRefresh: () => ref.read(chatListProvider.notifier).fetch(),
            child: Builder(
              builder: (_) {
                if (chatState.isLoading && chatState.chats.isEmpty) {
                  return const Center(
                    child: CircularProgressIndicator(color: AppColors.primary),
                  );
                }
                if (chatState.error != null && chatState.chats.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.wifi_off,
                            size: 48, color: AppColors.textSecondary),
                        const SizedBox(height: 12),
                        Text(chatState.error!,
                            style: AppTextStyles.bodyMedium
                                .copyWith(color: AppColors.textSecondary)),
                        const SizedBox(height: 16),
                        TextButton(
                          onPressed: () =>
                              ref.read(chatListProvider.notifier).fetch(),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  );
                }
                if (chatState.chats.isEmpty) {
                  return Center(
                    child: Text(
                      'No conversations yet',
                      style: AppTextStyles.bodyMedium
                          .copyWith(color: AppColors.textSecondary),
                    ),
                  );
                }
                // Active chats — show banner at top
                final activeChats = chatState.chats
                    .where((c) =>
                        c.unread > 0 ||
                        DateTime.now()
                                .difference(c.lastAt)
                                .inMinutes <
                            15)
                    .toList();

                return CustomScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  slivers: [
                    // Active chats banner
                    if (activeChats.isNotEmpty)
                      SliverToBoxAdapter(
                        child: _ActiveChatsBanner(
                          chats: activeChats,
                          onTap: (chat) => context.push(
                            '/chats/${chat.userId}',
                            extra: chat,
                          ),
                        ),
                      ),

                    // Full chat list
                    SliverList(
                      delegate: SliverChildBuilderDelegate(
                        (_, i) {
                          final chat = chatState.chats[i];
                          final isLast =
                              i == chatState.chats.length - 1;
                          return Column(
                            children: [
                              ChatTile(
                                chat: chat,
                                onTap: () => context.push(
                                  '/chats/${chat.userId}',
                                  extra: chat,
                                ),
                              ),
                              if (!isLast)
                                const Divider(
                                    height: 1,
                                    indent: 72,
                                    endIndent: 16),
                            ],
                          );
                        },
                        childCount: chatState.chats.length,
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

// ── Active Chats Banner ───────────────────────────────────────────────────────

class _ActiveChatsBanner extends StatelessWidget {
  final List<ChatItem> chats;
  final void Function(ChatItem) onTap;

  const _ActiveChatsBanner({
    required this.chats,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF8B0D1A), Color(0xFFBB1A2A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF8B0D1A).withOpacity(0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.bolt,
                      color: Colors.white, size: 16),
                ),
                const SizedBox(width: 8),
                Text(
                  'Active Chats',
                  style: AppTextStyles.titleMedium.copyWith(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${chats.length} active',
                    style: AppTextStyles.caption.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            // Active chat chips
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: chats.take(5).map((chat) {
                final initials = chat.name.isNotEmpty
                    ? chat.name
                        .trim()
                        .split(' ')
                        .map((w) => w[0])
                        .take(2)
                        .join()
                        .toUpperCase()
                    : '?';
                return GestureDetector(
                  onTap: () => onTap(chat),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.15),
                      borderRadius: BorderRadius.circular(20),
                      border:
                          Border.all(color: Colors.white.withOpacity(0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircleAvatar(
                          radius: 11,
                          backgroundColor: Colors.white.withOpacity(0.3),
                          child: Text(
                            initials,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              fontFamily: 'Poppins',
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          chat.name.split(' ').first,
                          style: AppTextStyles.bodySmall.copyWith(
                            color: Colors.white,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (chat.unread > 0) ...[
                          const SizedBox(width: 5),
                          Container(
                            width: 16,
                            height: 16,
                            decoration: BoxDecoration(
                              color: Colors.white,
                              shape: BoxShape.circle,
                            ),
                            child: Center(
                              child: Text(
                                '${chat.unread}',
                                style: const TextStyle(
                                  color: Color(0xFF8B0D1A),
                                  fontSize: 9,
                                  fontWeight: FontWeight.w800,
                                  fontFamily: 'Poppins',
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }
}
