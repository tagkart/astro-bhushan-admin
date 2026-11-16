import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zego_express_engine/zego_express_engine.dart';
import '../api/calls_api.dart';
import '../core/app_colors.dart';
import '../providers/calls_provider.dart';
import '../providers/settings_provider.dart';

/// Persistent banner shown at the top of the app when a call is active.
/// Shows: caller name | elapsed time | price | mute stub | end call
class ActiveCallBanner extends ConsumerStatefulWidget {
  const ActiveCallBanner({super.key});

  @override
  ConsumerState<ActiveCallBanner> createState() => _ActiveCallBannerState();
}

class _ActiveCallBannerState extends ConsumerState<ActiveCallBanner> {
  Timer?    _timer;
  Duration  _elapsed   = Duration.zero;
  double    _charged   = 0.0;
  bool      _muted     = false;
  DateTime? _startedAt;

  @override
  void initState() {
    super.initState();
    _startedAt = DateTime.now();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final elapsed = DateTime.now().difference(_startedAt!);
      final rate    = ref.read(settingsProvider).settings?.callRatePerMinute ?? 0.0;
      setState(() {
        _elapsed = elapsed;
        // Charge per minute (rate × full minutes elapsed, same as server)
        _charged = (elapsed.inMinutes) * rate;
      });
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _fmt(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _end(int requestId) async {
    _timer?.cancel();
    // Stop ZEGO if still connected
    try {
      await ZegoExpressEngine.instance.stopPublishingStream();
      await ZegoExpressEngine.destroyEngine();
    } catch (_) {}
    try { await CallsApi.instance.endCall(requestId); } catch (_) {}
    // Reset provider — banner disappears, polling goes back to normal
    ref.read(incomingCallProvider.notifier).endCall(requestId);
  }

  @override
  Widget build(BuildContext context) {
    final callState = ref.watch(incomingCallProvider);
    if (!callState.inCall) return const SizedBox.shrink();

    // Use active request or fallback empty
    final req = callState.active;

    return Material(
      color: Colors.transparent,
      child: Container(
        width: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFF8B0D1A), Color(0xFFBB1A2A)],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
        ),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          children: [
            // Green pulse dot
            Container(
              width: 8, height: 8,
              decoration: const BoxDecoration(
                color: Color(0xFF4CAF50),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),

            // Caller name
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    req?.name ?? 'On Call',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      fontFamily: 'Poppins',
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Row(
                    children: [
                      // Timer
                      Text(
                        _fmt(_elapsed),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontFamily: 'Poppins',
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Price
                      Text(
                        '₹${_charged.toStringAsFixed(2)}',
                        style: const TextStyle(
                          color: Color(0xFFFFD700),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'Poppins',
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            // Mute button
            GestureDetector(
              onTap: () => setState(() => _muted = !_muted),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: _muted
                      ? Colors.white.withOpacity(0.3)
                      : Colors.white.withOpacity(0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  _muted ? Icons.mic_off : Icons.mic,
                  color: Colors.white,
                  size: 16,
                ),
              ),
            ),
            const SizedBox(width: 8),

            // End call button
            GestureDetector(
              onTap: () => _end(req?.requestId ?? 0),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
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
                          fontFamily: 'Poppins',
                        )),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
