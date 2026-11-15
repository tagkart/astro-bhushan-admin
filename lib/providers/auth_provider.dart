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
    final id    = await _storage.read(key: AppConstants.keyAdminId);
    final name  = await _storage.read(key: AppConstants.keyAdminName);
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
      await _storage.write(key: AppConstants.keyAdminId,    value: result.admin.id.toString());
      await _storage.write(key: AppConstants.keyAdminName,  value: result.admin.name);
      await _storage.write(key: AppConstants.keyAdminEmail, value: result.admin.email);

      state = state.copyWith(
        token: result.token,
        admin: result.admin,
        isLoading: false,
      );

      // Register FCM token so server can push calls/messages to this device.
      await _registerFcmToken();

      return true;
    } catch (e) {
      state = state.copyWith(isLoading: false, error: _msg(e));
      return false;
    }
  }

  /// Logout: unregister FCM token FIRST so server stops pushing to this device,
  /// then clear local credentials.
  Future<void> logout() async {
    await _unregisterFcmToken();
    await _storage.deleteAll();
    state = const AuthState();
  }

  // ── FCM helpers ──────────────────────────────────────────────────────────────

  /// Register the current FCM token with the backend.
  /// Only runs when the user is authenticated.
  Future<void> _registerFcmToken() async {
    try {
      final fcmToken = await FirebaseMessaging.instance.getToken();
      if (fcmToken != null) {
        await AuthApi.instance.registerDevice(fcmToken);
        // Cache token so we can unregister it precisely on logout
        await _storage.write(key: AppConstants.keyFcmToken, value: fcmToken);
      }
    } catch (_) {}
  }

  /// Unregister the cached FCM token from the backend.
  /// Called before clearing credentials so the JWT is still valid for the API call.
  Future<void> _unregisterFcmToken() async {
    try {
      final fcmToken = await _storage.read(key: AppConstants.keyFcmToken)
          ?? await FirebaseMessaging.instance.getToken();
      if (fcmToken != null) {
        await AuthApi.instance.unregisterDevice(fcmToken);
      }
      // Delete local Firebase token so a fresh one is issued on next login
      await FirebaseMessaging.instance.deleteToken();
    } catch (_) {}
  }

  /// Called by FcmService when the token refreshes — only re-register if logged in.
  Future<void> onFcmTokenRefresh(String newToken) async {
    if (!state.isAuthenticated) return;
    try {
      await AuthApi.instance.registerDevice(newToken);
      await _storage.write(key: AppConstants.keyFcmToken, value: newToken);
    } catch (_) {}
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
