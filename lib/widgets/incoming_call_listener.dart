import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/fcm_service.dart';
import '../core/ringtone_service.dart';
import '../providers/calls_provider.dart';
import '../screens/incoming_call/incoming_call_screen.dart';

/// Wraps the app shell and watches for incoming calls.
/// Pushes IncomingCallScreen when a call arrives — works from foreground,
/// background, and terminated state (via FCM fullScreenIntent).
class IncomingCallListener extends ConsumerWidget {
  final Widget child;
  const IncomingCallListener({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<IncomingCallState>(incomingCallProvider, (prev, next) {
      final hadActive = prev?.active != null;
      final hasActive = next.active != null;
      final callJustEnded = hadActive && !hasActive && !next.inCall;

      // New call arrived — show ringing screen
      if (!hadActive && hasActive && !next.inCall) {
        // Cancel the notification (we're showing UI now)
        FcmService.instance.cancelCallNotification();

        Navigator.of(context, rootNavigator: true).push(
          PageRouteBuilder(
            fullscreenDialog: true,
            pageBuilder: (_, __, ___) =>
                IncomingCallScreen(request: next.active!),
            transitionsBuilder: (_, anim, __, child) => FadeTransition(
              opacity: anim,
              child: child,
            ),
          ),
        );
      }

      // Call ended / declined — cancel notification + stop ringtone + pop screen
      if (callJustEnded) {
        FcmService.instance.cancelCallNotification();
        RingtoneService.instance.stop();
        final nav = Navigator.of(context, rootNavigator: true);
        if (nav.canPop()) nav.pop();
      }
    });

    return child;
  }
}
