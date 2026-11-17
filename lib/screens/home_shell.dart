import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/app_colors.dart';
import '../providers/calls_provider.dart';
import '../widgets/active_call_banner.dart';
import 'call/active_call_screen.dart';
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
    // Cold start: the call may already be connecting before this screen exists
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) autoOpenCallScreen(context, ref);
    });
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
    ref.listen<IncomingCallState>(incomingCallProvider, (prev, next) {
      // A call started connecting (callkit Accept) -> open the call screen once
      if (next.hasCall && !(prev?.hasCall ?? false)) {
        autoOpenCallScreen(context, ref);
      }
      // Accept / connect failed -> tell the admin why
      if (next.error != null && next.error != prev?.error) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(next.error!),
          backgroundColor: AppColors.danger,
        ));
        Future.microtask(
            () => ref.read(incomingCallProvider.notifier).clearError());
      }
    });

    final callState  = ref.watch(incomingCallProvider);
    final screenOpen = ref.watch(callScreenOpenProvider);
    final showBanner = callState.hasCall && !screenOpen;

    return Scaffold(
      body: Column(
        children: [
          // ── Active call banner (top, below the status bar) ────────────
          if (showBanner)
            const SafeArea(bottom: false, child: ActiveCallBanner()),

          // ── Main screen content ───────────────────────────────────────
          // The banner already takes the status-bar inset, so the screen's
          // own AppBar must not add it a second time.
          Expanded(
            child: showBanner
                ? MediaQuery.removePadding(
                    context: context, removeTop: true, child: _body)
                : _body,
          ),
        ],
      ),
      bottomNavigationBar: BottomNavigationBar(
        currentIndex: _currentTab,
        onTap: _onTap,
        items: const [
          BottomNavigationBarItem(
            icon: Icon(Icons.chat_bubble_outline),
            activeIcon: Icon(Icons.chat_bubble),
            label: 'Chats',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.phone_outlined),
            activeIcon: Icon(Icons.phone),
            label: 'Calls',
          ),
          BottomNavigationBarItem(
            icon: Icon(Icons.settings_outlined),
            activeIcon: Icon(Icons.settings),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}
