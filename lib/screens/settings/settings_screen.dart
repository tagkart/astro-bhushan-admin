import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../core/call_audio_settings.dart';
import '../../core/call_engine.dart';
import '../../core/call_session_service.dart';
import '../../providers/auth_provider.dart';
import '../../providers/settings_provider.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final _chatRateCtrl = TextEditingController();
  final _callRateCtrl = TextEditingController();
  bool _ratesDirty = false;

  @override
  void dispose() {
    _chatRateCtrl.dispose();
    _callRateCtrl.dispose();
    super.dispose();
  }

  void _syncRates(double chat, double call) {
    if (!_ratesDirty) {
      _chatRateCtrl.text = chat.toStringAsFixed(2);
      _callRateCtrl.text = call.toStringAsFixed(2);
    }
  }

  Future<void> _saveRates() async {
    final chat = double.tryParse(_chatRateCtrl.text);
    final call = double.tryParse(_callRateCtrl.text);
    if (chat == null || call == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter valid rate values'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }
    setState(() => _ratesDirty = false);
    await ref
        .read(settingsProvider.notifier)
        .saveRates(chatRate: chat, callRate: call);
  }

  Future<void> _logout() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Logout'),
        content: const Text('Are you sure you want to log out?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Logout',
                style: TextStyle(color: AppColors.danger)),
          ),
        ],
      ),
    );
    if (confirm == true && mounted) {
      await ref.read(authProvider.notifier).logout();
      if (mounted) context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(settingsProvider);
    final auth = ref.watch(authProvider);
    final settings = state.settings;

    // Sync rate fields when settings load (only if not dirty)
    if (settings != null) {
      _syncRates(settings.chatRatePerMinute, settings.callRatePerMinute);
    }

    // Snackbar feedback
    ref.listen<SettingsState>(settingsProvider, (_, next) {
      if (next.successMessage != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.successMessage!),
            backgroundColor: AppColors.success,
          ),
        );
        ref.read(settingsProvider.notifier).clearMessages();
      }
      if (next.error != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(next.error!),
            backgroundColor: AppColors.danger,
          ),
        );
        ref.read(settingsProvider.notifier).clearMessages();
      }
    });

    return Column(
      children: [
        AppBar(title: const Text('Settings')),
        Expanded(
          child: state.isLoading && settings == null
              ? const Center(
                  child: CircularProgressIndicator(color: AppColors.primary))
              : RefreshIndicator(
                  color: AppColors.primary,
                  onRefresh: () => ref.read(settingsProvider.notifier).fetch(),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      // ── Availability card ──────────────────────────
                      _AvailabilityCard(
                        isOnline: settings?.astrologerOnline ?? false,
                        onToggle: (v) =>
                            ref.read(settingsProvider.notifier).setOnline(v),
                      ),
                      const SizedBox(height: 16),

                      // ── Rates card ────────────────────────────────
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.currency_rupee,
                                      color: AppColors.primary),
                                  const SizedBox(width: 8),
                                  Text('Per-Minute Rates',
                                      style: AppTextStyles.titleMedium),
                                ],
                              ),
                              const SizedBox(height: 20),
                              _RateField(
                                controller: _chatRateCtrl,
                                label: 'Chat Rate (₹/min)',
                                icon: Icons.chat_bubble_outline,
                                onChanged: (_) =>
                                    setState(() => _ratesDirty = true),
                              ),
                              const SizedBox(height: 14),
                              _RateField(
                                controller: _callRateCtrl,
                                label: 'Audio Call Rate (₹/min)',
                                icon: Icons.phone_outlined,
                                onChanged: (_) =>
                                    setState(() => _ratesDirty = true),
                              ),
                              const SizedBox(height: 20),
                              SizedBox(
                                width: double.infinity,
                                child: ElevatedButton(
                                  onPressed:
                                      state.isSaving ? null : _saveRates,
                                  child: state.isSaving
                                      ? const SizedBox(
                                          height: 20,
                                          width: 20,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                            color: Colors.white,
                                          ),
                                        )
                                      : const Text('Save Rates'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // ── Call audio (echo / noise / volume) ────────
                      const _CallAudioCard(),
                      const SizedBox(height: 16),

                      // ── Profile info card ─────────────────────────
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.person_outline,
                                      color: AppColors.primary),
                                  const SizedBox(width: 8),
                                  Text('Profile',
                                      style: AppTextStyles.titleMedium),
                                ],
                              ),
                              const SizedBox(height: 16),
                              _InfoRow(
                                  label: 'Name',
                                  value: settings?.astrologerName ??
                                      auth.admin?.name ??
                                      '—'),
                              const Divider(height: 20),
                              _InfoRow(
                                  label: 'Email',
                                  value: settings?.email ??
                                      auth.admin?.email ??
                                      '—'),
                              if (settings?.astrologerBio.isNotEmpty == true) ...[
                                const Divider(height: 20),
                                _InfoRow(
                                    label: 'Bio',
                                    value: settings!.astrologerBio),
                              ],
                              if (settings?.astrologerSpecialties.isNotEmpty ==
                                  true) ...[
                                const Divider(height: 20),
                                _InfoRow(
                                    label: 'Specialties',
                                    value: settings!.astrologerSpecialties),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 24),

                      // ── Logout ────────────────────────────────────
                      OutlinedButton.icon(
                        onPressed: _logout,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          side: const BorderSide(color: AppColors.danger),
                          minimumSize: const Size.fromHeight(50),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.logout),
                        label: const Text('Logout',
                            style: TextStyle(
                                fontWeight: FontWeight.w600, fontSize: 16)),
                      ),
                      const SizedBox(height: 32),
                    ],
                  ),
                ),
        ),
      ],
    );
  }
}

// ── Availability card ─────────────────────────────────────────────────────────

class _AvailabilityCard extends StatelessWidget {
  final bool isOnline;
  final ValueChanged<bool> onToggle;

  const _AvailabilityCard({required this.isOnline, required this.onToggle});

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        color: isOnline ? AppColors.success : AppColors.danger,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: (isOnline ? AppColors.success : AppColors.danger)
                .withOpacity(0.4),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isOnline ? 'You are ONLINE' : 'You are OFFLINE',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    fontFamily: 'Poppins',
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isOnline
                      ? 'Clients can reach you now'
                      : 'Clients cannot reach you',
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                    fontFamily: 'Poppins',
                  ),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: 1.2,
            child: Switch(
              value: isOnline,
              onChanged: onToggle,
              activeColor: Colors.white,
              activeTrackColor: Colors.white30,
              inactiveThumbColor: Colors.white,
              inactiveTrackColor: Colors.white30,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Call audio card ───────────────────────────────────────────────────────────
// Echo cancel / noise cut / volume control for calls. Saved on this phone, so
// the admin can try each option without building a new APK.

class _CallAudioCard extends StatefulWidget {
  const _CallAudioCard();

  @override
  State<_CallAudioCard> createState() => _CallAudioCardState();
}

class _CallAudioCardState extends State<_CallAudioCard> {
  CallAudioSettings? _s;
  bool _saving = false;
  CallEngine _engine = CallEngine.web;

  static const _engineLabels = {
    CallEngine.web: 'Web (recommended)',
    CallEngine.native: 'App (native)',
  };

  static const _levelLabels = {
    AudioLevel.auto: 'Auto (recommended)',
    AudioLevel.off: 'Off',
    AudioLevel.soft: 'Soft (halka)',
    AudioLevel.medium: 'Medium',
    AudioLevel.aggressive: 'Aggressive (tez)',
  };
  static const _gainLabels = {
    GainMode.auto: 'Auto (recommended)',
    GainMode.on: 'On',
    GainMode.off: 'Off',
  };

  @override
  void initState() {
    super.initState();
    CallEnginePref.load().then((e) {
      if (mounted) setState(() => _engine = e);
    });
    CallAudioSettings.load().then((s) {
      if (mounted) setState(() => _s = s);
    });
  }

  Future<void> _save() async {
    final s = _s;
    if (s == null) return;
    setState(() => _saving = true);
    await s.save();
    final live = CallSessionService.instance.isConnected;
    if (live) await CallSessionService.instance.applyAudioSettings(s);
    if (!mounted) return;
    setState(() => _saving = false);
    final msg = !live
        ? 'Saved. Applies from the next call.'
        : s.isAllAuto
            ? 'Saved. "Auto" takes effect from the next call.'
            : 'Saved and applied to the current call.';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.success),
    );
  }

  Widget _dropdown<T>({
    required String label,
    required String hint,
    required T value,
    required Map<T, String> items,
    required ValueChanged<T> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        DropdownButtonFormField<T>(
          value: value,
          isExpanded: true,
          decoration: InputDecoration(labelText: label),
          items: items.entries
              .map((e) => DropdownMenuItem<T>(value: e.key, child: Text(e.value)))
              .toList(),
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
        const SizedBox(height: 4),
        Text(hint,
            style: AppTextStyles.caption
                .copyWith(color: AppColors.textSecondary)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: s == null
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.primary))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.graphic_eq, color: AppColors.primary),
                      const SizedBox(width: 8),
                      Text('Call Audio', style: AppTextStyles.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Try one option at a time, save, then make a test call.',
                    style: AppTextStyles.bodySmall
                        .copyWith(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 18),
                  _dropdown<CallEngine>(
                    label: 'Call system',
                    hint: 'Web = same audio engine as the website (clearer). '
                        'App = native engine. Applies from the next call. '
                        'The options below apply only to App.',
                    value: _engine,
                    items: _engineLabels,
                    onChanged: (v) {
                      setState(() => _engine = v);
                      CallEnginePref.save(v);
                    },
                  ),
                  const SizedBox(height: 16),
                  _dropdown<AudioLevel>(
                    label: 'Echo cancel (AEC)',
                    hint: 'Removes your own voice coming back from the speaker.',
                    value: s.echoCancel,
                    items: _levelLabels,
                    onChanged: (v) => setState(() => _s = CallAudioSettings(
                        echoCancel: v,
                        noiseCut: s.noiseCut,
                        volumeControl: s.volumeControl)),
                  ),
                  const SizedBox(height: 16),
                  _dropdown<AudioLevel>(
                    label: 'Noise cut (ANS)',
                    hint: 'Removes background noise. Stronger = more robotic voice.',
                    value: s.noiseCut,
                    items: _levelLabels,
                    onChanged: (v) => setState(() => _s = CallAudioSettings(
                        echoCancel: s.echoCancel,
                        noiseCut: v,
                        volumeControl: s.volumeControl)),
                  ),
                  const SizedBox(height: 16),
                  _dropdown<GainMode>(
                    label: 'Volume control (AGC)',
                    hint: 'Keeps your voice level steady (near / far from mic).',
                    value: s.volumeControl,
                    items: _gainLabels,
                    onChanged: (v) => setState(() => _s = CallAudioSettings(
                        echoCancel: s.echoCancel,
                        noiseCut: s.noiseCut,
                        volumeControl: v)),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _saving ? null : _save,
                      child: _saving
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Save Audio Settings'),
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ── Rate field ────────────────────────────────────────────────────────────────

class _RateField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final ValueChanged<String>? onChanged;

  const _RateField({
    required this.controller,
    required this.label,
    required this.icon,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [
        FilteringTextInputFormatter.allow(RegExp(r'^\d+\.?\d{0,2}')),
      ],
      onChanged: onChanged,
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: Icon(icon, color: AppColors.primary),
        prefixText: '₹ ',
      ),
    );
  }
}

// ── Info row ──────────────────────────────────────────────────────────────────

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 90,
          child: Text(label,
              style: AppTextStyles.bodySmall
                  .copyWith(color: AppColors.textSecondary)),
        ),
        Expanded(
          child: Text(value, style: AppTextStyles.bodyMedium),
        ),
      ],
    );
  }
}
