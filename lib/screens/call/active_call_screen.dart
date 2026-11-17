import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../providers/calls_provider.dart';

/// "mm:ss", or "h:mm:ss" after an hour.
String formatCallDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

/// Opens the in-call screen. No-op if it is already open.
void openCallScreen(BuildContext context, WidgetRef ref) {
  if (ref.read(callScreenOpenProvider)) return;
  Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute(builder: (_) => const ActiveCallScreen()),
  );
}

int? _autoOpenedForRequest;

/// Opens the call screen once per call, when a call starts connecting.
/// After that the admin can minimise it and come back via the banner.
void autoOpenCallScreen(BuildContext context, WidgetRef ref) {
  final s = ref.read(incomingCallProvider);
  final id = s.active?.requestId;
  if (!s.hasCall || id == null || _autoOpenedForRequest == id) return;
  _autoOpenedForRequest = id;
  openCallScreen(context, ref);
}

/// In-call UI. Pure UI: the call itself lives in incomingCallProvider /
/// CallSessionService, so going back here does NOT end the call.
class ActiveCallScreen extends ConsumerStatefulWidget {
  const ActiveCallScreen({super.key});

  @override
  ConsumerState<ActiveCallScreen> createState() => _ActiveCallScreenState();
}

class _ActiveCallScreenState extends ConsumerState<ActiveCallScreen> {
  Timer? _ticker;
  bool _closing = false;
  late final StateController<bool> _openCtrl;

  @override
  void initState() {
    super.initState();
    _openCtrl = ref.read(callScreenOpenProvider.notifier);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _openCtrl.state = true;
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    final ctrl = _openCtrl;
    Future.microtask(() => ctrl.state = false);
    super.dispose();
  }

  void _close() {
    if (_closing || !mounted) return;
    _closing = true;
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(incomingCallProvider);
    final calls = ref.read(incomingCallProvider.notifier);

    // Call ended (either side) -> leave this screen
    ref.listen<IncomingCallState>(incomingCallProvider, (_, next) {
      if (!next.hasCall) _close();
    });
    if (!s.hasCall) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _close());
    }

    final req = s.active;
    final name = (req?.name.isNotEmpty ?? false) ? req!.name : 'Caller';
    final elapsed = s.connectedAt == null
        ? Duration.zero
        : DateTime.now().difference(s.connectedAt!);

    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      body: SafeArea(
        child: Column(
          children: [
            // Minimise: call keeps running, banner shows in the app
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => Navigator.of(context).pop(),
                icon: const Icon(Icons.keyboard_arrow_down,
                    color: Colors.white70),
                label: Text('Minimise',
                    style: AppTextStyles.bodySmall
                        .copyWith(color: Colors.white70)),
              ),
            ),
            const Spacer(),
            Container(
              width: 100,
              height: 100,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primaryLight,
                boxShadow: [
                  BoxShadow(
                    color: (s.inCall ? AppColors.success : AppColors.primary)
                        .withOpacity(0.4),
                    blurRadius: 24,
                    spreadRadius: 6,
                  )
                ],
              ),
              child: Center(
                child: Text(
                  name[0].toUpperCase(),
                  style: AppTextStyles.displayLarge
                      .copyWith(color: AppColors.primary, fontSize: 44),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(name,
                style: AppTextStyles.headlineMedium
                    .copyWith(color: Colors.white, fontSize: 24)),
            if (req?.userCode.isNotEmpty ?? false) ...[
              const SizedBox(height: 6),
              Text(req!.userCode,
                  style:
                      AppTextStyles.bodySmall.copyWith(color: Colors.white54)),
            ],
            const SizedBox(height: 14),
            Text(
              s.inCall ? formatCallDuration(elapsed) : 'Connecting…',
              style: TextStyle(
                color: s.inCall ? AppColors.success : Colors.white54,
                fontSize: s.inCall ? 32 : 16,
                fontWeight: s.inCall ? FontWeight.w700 : FontWeight.w400,
                fontFamily: 'Poppins',
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _ControlButton(
                    icon: s.muted ? Icons.mic_off : Icons.mic,
                    label: s.muted ? 'Unmute' : 'Mute',
                    active: s.muted,
                    onTap: s.inCall ? calls.toggleMute : null,
                  ),
                  _ControlButton(
                    icon: s.speakerOn ? Icons.volume_up : Icons.hearing,
                    label: s.speakerOn ? 'Speaker' : 'Earpiece',
                    active: s.speakerOn,
                    onTap: s.inCall ? calls.toggleSpeaker : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            GestureDetector(
              onTap: calls.hangUp,
              child: Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: AppColors.danger,
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                        color: AppColors.danger.withOpacity(0.5),
                        blurRadius: 16,
                        spreadRadius: 2)
                  ],
                ),
                child:
                    const Icon(Icons.call_end, color: Colors.white, size: 30),
              ),
            ),
            const SizedBox(height: 8),
            Text('End Call',
                style:
                    AppTextStyles.bodySmall.copyWith(color: Colors.white70)),
            const SizedBox(height: 40),
          ],
        ),
      ),
    );
  }
}

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback? onTap;

  const _ControlButton({
    required this.icon,
    required this.label,
    required this.active,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: onTap == null ? 0.4 : 1,
      child: GestureDetector(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: active ? Colors.white30 : Colors.white12,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, color: Colors.white, size: 24),
            ),
            const SizedBox(height: 6),
            Text(label,
                style:
                    AppTextStyles.caption.copyWith(color: Colors.white70)),
          ],
        ),
      ),
    );
  }
}
