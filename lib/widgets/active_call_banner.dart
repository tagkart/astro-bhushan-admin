import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/calls_provider.dart';
import '../providers/settings_provider.dart';
import '../screens/call/active_call_screen.dart';

/// Strip shown at the top of the app while a call is connecting or live.
/// Tap = open the call screen. Hidden while the call screen itself is open.
class ActiveCallBanner extends ConsumerStatefulWidget {
  const ActiveCallBanner({super.key});

  @override
  ConsumerState<ActiveCallBanner> createState() => _ActiveCallBannerState();
}

class _ActiveCallBannerState extends ConsumerState<ActiveCallBanner> {
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && ref.read(incomingCallProvider).inCall) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(incomingCallProvider);
    final screenOpen = ref.watch(callScreenOpenProvider);
    if (!s.hasCall || screenOpen) return const SizedBox.shrink();

    final calls = ref.read(incomingCallProvider.notifier);
    final rate =
        ref.watch(settingsProvider).settings?.callRatePerMinute ?? 0.0;
    final elapsed = s.connectedAt == null
        ? Duration.zero
        : DateTime.now().difference(s.connectedAt!);
    // Server bills minute 1 on accept, then one more per started minute
    final charged = s.inCall ? (elapsed.inMinutes + 1) * rate : 0.0;
    final name = s.active?.name.isNotEmpty == true ? s.active!.name : 'On call';

    const white = TextStyle(
        color: Colors.white,
        fontSize: 13,
        fontWeight: FontWeight.w600,
        fontFamily: 'Poppins');
    const sub = TextStyle(
        color: Colors.white70,
        fontSize: 11,
        fontFamily: 'Poppins',
        fontFeatures: [FontFeature.tabularFigures()]);

    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF8B0D1A), Color(0xFFBB1A2A)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
        ),
        child: InkWell(
          onTap: () => openCallScreen(context, ref),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: s.inCall
                        ? const Color(0xFF4CAF50)
                        : const Color(0xFFFFC107),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(name,
                          style: white,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis),
                      if (s.inCall)
                        Row(children: [
                          Text(formatCallDuration(elapsed), style: sub),
                          const SizedBox(width: 8),
                          Text('₹${charged.toStringAsFixed(2)}',
                              style: sub.copyWith(
                                  color: const Color(0xFFFFD700),
                                  fontWeight: FontWeight.w600)),
                          const SizedBox(width: 8),
                          const Text('Tap to open', style: sub),
                        ])
                      else
                        const Text('Connecting…', style: sub),
                    ],
                  ),
                ),
                if (s.inCall)
                  GestureDetector(
                    onTap: calls.toggleMute,
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: Colors.white.withOpacity(s.muted ? 0.3 : 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(s.muted ? Icons.mic_off : Icons.mic,
                          color: Colors.white, size: 16),
                    ),
                  ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: calls.hangUp,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white30),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.call_end, color: Colors.white, size: 14),
                        SizedBox(width: 4),
                        Text('End',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                fontFamily: 'Poppins')),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
