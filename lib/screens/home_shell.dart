import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/app_colors.dart';
import '../providers/calls_provider.dart';
import '../widgets/active_call_banner.dart';
import '../widgets/incoming_call_listener.dart';
import 'chat_list/chat_list_screen.dart';
import 'call_history/call_history_screen.dart';
import 'settings/settings_screen.dart';

class HomeShell extends ConsumerStatefulWidget {
  final int tab;
  const HomeShell({super.key, required this.tab});

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  late int _currentTab;

  @override
  void initState() {
    super.initState();
    _currentTab = widget.tab;
  }

  @override
  void didUpdateWidget(HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      setState(() => _currentTab = widget.tab);
    }
  }

  static const _routes = ['/chats', '/calls', '/settings'];

  void _onTap(int index) {
    setState(() => _currentTab = index);
    context.go(_routes[index]);
  }

  Widget get _body {
    switch (_currentTab) {
      case 1:  return const CallHistoryScreen();
      case 2:  return const SettingsScreen();
      default: return const ChatListScreen();
    }
  }

  @override
  Widget build(BuildContext context) {
    final incomingState = ref.watch(incomingCallProvider);
    final hasIncoming   = incomingState.active != null && !incomingState.inCall;
    final callActive    = incomingState.inCall;

    return IncomingCallListener(
      child: Scaffold(
        body: Column(
          children: [
            // ── Active call banner (shown when call is live) ───────────
            // SafeArea top only — so it respects status bar height
            if (callActive)
              SafeArea(
                bottom: false,
                child: const ActiveCallBanner(),
              ),

            // ── Main screen content ────────────────────────────────────
            Expanded(child: _body),
          ],
        ),
        bottomNavigationBar: BottomNavigationBar(
          currentIndex: _currentTab,
          onTap: _onTap,
          items: [
            const BottomNavigationBarItem(
              icon: Icon(Icons.chat_bubble_outline),
              activeIcon: Icon(Icons.chat_bubble),
              label: 'Chats',
            ),
            BottomNavigationBarItem(
              icon: Stack(
                clipBehavior: Clip.none,
                children: [
                  const Icon(Icons.phone_outlined),
                  if (hasIncoming)
                    Positioned(
                      right: -4, top: -4,
                      child: Container(
                        width: 10, height: 10,
                        decoration: const BoxDecoration(
                          color: AppColors.danger,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              activeIcon: const Icon(Icons.phone),
              label: 'Calls',
            ),
            const BottomNavigationBarItem(
              icon: Icon(Icons.settings_outlined),
              activeIcon: Icon(Icons.settings),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}
