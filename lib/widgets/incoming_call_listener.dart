import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../providers/calls_provider.dart';
import '../screens/incoming_call/incoming_call_screen.dart';

/// Wraps the app shell and watches for incoming calls.
/// When a call arrives it pushes the [IncomingCallScreen] on top.
class IncomingCallListener extends ConsumerWidget {
  final Widget child;
  const IncomingCallListener({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.listen<IncomingCallState>(incomingCallProvider, (prev, next) {
      final hadActive = prev?.active != null;
      final hasActive = next.active != null;

      if (!hadActive && hasActive && !next.inCall) {
        // New incoming call — show ringing screen
        Navigator.of(context, rootNavigator: true).push(
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) =>
                IncomingCallScreen(request: next.active!),
          ),
        );
      }
    });

    return child;
  }
}
