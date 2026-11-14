import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../api/auth_api.dart';
import '../core/constants.dart';
import '../models/admin.dart';

// ── Auth state ────────────────────────────────────────────────────────────────

class AuthState {
  final Admin? admin;
  final String? token;
  final bool isLoading;
  final String? error;

  const AuthState({
    this.admin,
    this.token,
    this.isLoading = false,
    this.error,
  });

  bool get isAuthenticated => token != null && admin != null;

  AuthState copyWith({
    Admin? admin,
    String? token,
    bool? isLoading,
    String? error,
    bool clearError = false,
    bool clearAuth = false,
  }) =>
      AuthState(
        admin: clearAuth ? null : (admin ?? this.admin),
        token: clearAuth ? null : (token ?? this.token),
        isLoading: isLoading ?? this.isLoading,
        error: clearError ? null : (error ?? this.error),
      );
}

// ── Notifier ──────────────────────────────────────────────────────────────────

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier() : super(const AuthState()) {
    _restoreSession();
  }

  final _storage = const FlutterSecureStorage();

  Future<void> _restoreSession() async {
    final token = await _storage.read(key: AppConstants.keyToken);
    if (token == null) return;

    final id = await _storage.read(key: AppConstants.keyAdminId);
    final name = await _storage.read(key: AppConstants.keyAdminName);
    final email = await _storage.read(key: AppConstants.keyAdminEmail);

    if (id != null && name != null && email != null) {
      state = state.copyWith(
        token: token,
        admin: Admin(id: int.parse(id), name: name, email: email),
      );
    }
  }

  Future<bool> login(String email, String password) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await AuthApi.instance.login(
        email: email,
        password: password,
      );
      await _storage.write(key: AppConstants.keyToken, value: result.token);
      await _storage.write(
          key: AppConstants.keyAdminId, value: result.admin.id.toString());
      await _storage.write(
          key: AppConstants.keyAdminName, value: result.admin.name);
      await _storage.write(
          key: AppConstants.keyAdminEmail, value: result.admin.email);

      state = state.copyWith(
        token: result.token,
        admin: result.admin,
        isLoading: false,
      );

      // Register FCM device token right after login
      try {
        final fcmToken = await FirebaseMessaging.instance.getToken();
        if (fcmToken != null) {
          await AuthApi.instance.registerDevice(fcmToken);
        }
      } catch (_) {}

      return true;
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        error: _msg(e),
      );
      return false;
    }
  }

  Future<void> logout() async {
    await _storage.deleteAll();
    state = const AuthState();
  }

  Future<void> registerDevice(String fcmToken) async {
    try {
      await AuthApi.instance.registerDevice(fcmToken);
    } catch (_) {
      // non-fatal — silent fail
    }
  }

  String _msg(Object e) => e.toString();
}

// ── Providers ─────────────────────────────────────────────────────────────────

final authProvider = StateNotifierProvider<AuthNotifier, AuthState>(
  (_) => AuthNotifier(),
);

final isAuthenticatedProvider = Provider<bool>(
  (ref) => ref.watch(authProvider).isAuthenticated,
);
