import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../api/settings_api.dart';
import '../models/settings.dart';

class SettingsState {
  final AstrologerSettings? settings;
  final bool isLoading;
  final bool isSaving;
  final String? error;
  final String? successMessage;

  const SettingsState({
    this.settings,
    this.isLoading = false,
    this.isSaving = false,
    this.error,
    this.successMessage,
  });

  SettingsState copyWith({
    AstrologerSettings? settings,
    bool? isLoading,
    bool? isSaving,
    String? error,
    String? successMessage,
    bool clearError = false,
    bool clearSuccess = false,
  }) =>
      SettingsState(
        settings: settings ?? this.settings,
        isLoading: isLoading ?? this.isLoading,
        isSaving: isSaving ?? this.isSaving,
        error: clearError ? null : (error ?? this.error),
        successMessage:
            clearSuccess ? null : (successMessage ?? this.successMessage),
      );
}

class SettingsNotifier extends StateNotifier<SettingsState> {
  SettingsNotifier() : super(const SettingsState()) {
    fetch();
  }

  Future<void> fetch() async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final s = await SettingsApi.instance.fetchSettings();
      state = state.copyWith(settings: s, isLoading: false);
    } catch (e) {
      state = state.copyWith(isLoading: false, error: e.toString());
    }
  }

  Future<void> setOnline(bool online) async {
    // Optimistic update
    if (state.settings == null) return;
    final prev = state.settings!;
    state = state.copyWith(
      settings: prev.copyWith(astrologerOnline: online),
      clearError: true,
    );
    try {
      final updated = await SettingsApi.instance.updateSettings({
        'astrologer_online': online,
      });
      state = state.copyWith(
        settings: updated,
        successMessage: online ? 'You are now Online' : 'You are now Offline',
      );
    } catch (e) {
      // Rollback
      state = state.copyWith(settings: prev, error: e.toString());
    }
  }

  Future<void> saveRates({
    required double chatRate,
    required double callRate,
  }) async {
    state = state.copyWith(isSaving: true, clearError: true, clearSuccess: true);
    try {
      final updated = await SettingsApi.instance.updateSettings({
        'chat_rate_per_minute': chatRate,
        'call_rate_per_minute': callRate,
      });
      state = state.copyWith(
        settings: updated,
        isSaving: false,
        successMessage: 'Rates updated successfully',
      );
    } catch (e) {
      state = state.copyWith(isSaving: false, error: e.toString());
    }
  }

  void clearMessages() {
    state = state.copyWith(clearError: true, clearSuccess: true);
  }
}

final settingsProvider =
    StateNotifierProvider<SettingsNotifier, SettingsState>(
  (_) => SettingsNotifier(),
);
