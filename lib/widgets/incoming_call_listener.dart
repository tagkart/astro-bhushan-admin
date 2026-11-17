import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/fcm_service.dart';
import '../core/ringtone_service.dart';
import '../providers/calls_provider.dart';
import '../screens/incoming_call/incoming_call_screen.dart';
// ActiveCallScreen is defined in the same file as IncomingCallScreen

/// Wraps the app shell and watches for incoming calls.
class IncomingCallListener extends ConsumerWidget {
  final Widget child;
  const IncomingCallListener({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<IncomingCallState>(incomingCallProvider, (prev, next) {
      final hadActive  = prev?.active  != null;
      final hasActive  = next.active   != null;
      final wasInCall  = prev?.inCall  ?? false;
      final nowInCall  = next.inCall;

      // ── Callkit Accept path ──────────────────────────────────────────
      // acceptFromCallkit() sets inCall=true + session when API succeeds.
      // Push ActiveCallScreen directly — bypass IncomingCallScreen.
      if (!wasInCall && nowInCall && next.session != null && next.active != null) {
        FcmService.instance.endAllCallkitCalls();
        Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(
            builder: (_) => ActiveCallScreen(
              request: next.active!,
              session: next.session!,
            ),
          ),
        );
        return;
      }

      // ── Normal (foreground) incoming call path ───────────────────────
      // setIncomingFromCallkit or old polling set active without inCall.
      if (!hadActive && hasActive && !nowInCall) {
        FcmService.instance.cancelCallNotification();
        Navigator.of(context, rootNavigator: true).push(
          PageRouteBuilder(
            fullscreenDialog: true,
            pageBuilder: (_, __, ___) =>
                IncomingCallScreen(request: next.active!),
            transitionsBuilder: (_, anim, __, child) =>
                FadeTransition(opacity: anim, child: child),
          ),
        );
      }

      // ── Call ended / declined ────────────────────────────────────────
      if (hadActive && !hasActive && !nowInCall) {
        FcmService.instance.cancelCallNotification();
        RingtoneService.instance.stop();
        final nav = Navigator.of(context, rootNavigator: true);
        if (nav.canPop()) nav.pop();
      }
    });

    return child;
  }
}
