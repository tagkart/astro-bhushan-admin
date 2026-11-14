import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../models/chat.dart';
import '../providers/auth_provider.dart';
import '../screens/login/login_screen.dart';
import '../screens/home_shell.dart';
import '../screens/chat_box/chat_box_screen.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final authState = ref.watch(authProvider);

  return GoRouter(
    initialLocation: authState.isAuthenticated ? '/chats' : '/login',
    redirect: (context, state) {
      final isAuthenticated = authState.isAuthenticated;
      final isLoginPage = state.matchedLocation == '/login';

      if (!isAuthenticated && !isLoginPage) return '/login';
      if (isAuthenticated && isLoginPage) return '/chats';
      return null;
    },
    routes: [
      // ── Auth ──────────────────────────────────────────────────────
      GoRoute(
        path: '/login',
        builder: (_, __) => const LoginScreen(),
      ),

      // ── Main tabs ─────────────────────────────────────────────────
      GoRoute(
        path: '/chats',
        builder: (_, __) => const HomeShell(tab: 0),
        routes: [
          GoRoute(
            path: ':uid',
            builder: (_, state) {
              final chat = state.extra as ChatItem;
              return ChatBoxScreen(chat: chat);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/calls',
        builder: (_, __) => const HomeShell(tab: 1),
      ),
      GoRoute(
        path: '/settings',
        builder: (_, __) => const HomeShell(tab: 2),
      ),
    ],
    errorBuilder: (_, state) => Scaffold(
      body: Center(
        child: Text('Page not found: ${state.error}'),
      ),
    ),
  );
});
