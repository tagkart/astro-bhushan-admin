import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:webview_flutter_android/webview_flutter_android.dart';
import '../core/constants.dart';
import '../core/web_call_bridge.dart';
import '../models/call_rtc.dart';
import '../providers/calls_provider.dart';

/// Wraps the whole app. While a "web engine" call is active it keeps a 1x1
/// WebView alive behind the app UI. That WebView runs app_call.html, which
/// plays/publishes the call audio with the same ZEGO web code as the website.
/// All visible call UI (call screen, banner) stays in Flutter.
class WebCallHost extends ConsumerWidget {
  final Widget child;
  const WebCallHost({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(incomingCallProvider);
    final session = s.session;
    final req = s.active;
    final show = s.useWeb && session != null && req != null;

    return Stack(
      fit: StackFit.expand,
      children: [
        if (show)
          Positioned(
            left: 0,
            top: 0,
            width: 1,
            height: 1,
            child: IgnorePointer(
              child: _WebCallView(
                key: ValueKey('webcall-${req.requestId}'),
                requestId: req.requestId,
                session: session,
              ),
            ),
          ),
        // App UI on top: the WebView stays attached (so it keeps running)
        // but is never seen. The key keeps the app's Navigator in place when
        // the WebView is added / removed above it; without it Flutter would
        // match children by position and rebuild the whole app UI (losing the
        // call screen and banner state) every time a call starts or ends.
        KeyedSubtree(key: const ValueKey('app-root'), child: child),
      ],
    );
  }
}

class _WebCallView extends ConsumerStatefulWidget {
  final int requestId;
  final ZegoSession session;
  const _WebCallView({
    super.key,
    required this.requestId,
    required this.session,
  });

  @override
  ConsumerState<_WebCallView> createState() => _WebCallViewState();
}

class _WebCallViewState extends ConsumerState<_WebCallView> {
  late final WebViewController _c;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _c = WebViewController(
      // Grant the page microphone access (app already holds RECORD_AUDIO)
      onPermissionRequest: (req) => req.grant(),
    );
    _c.setJavaScriptMode(JavaScriptMode.unrestricted);
    _c.setBackgroundColor(Colors.transparent);
    _c.addJavaScriptChannel('AstroCall', onMessageReceived: (m) => _onMessage(m.message));
    _c.setNavigationDelegate(NavigationDelegate(
      onWebResourceError: (e) {
        // Only a failure of the page itself matters, not of sub-resources
        if (e.isForMainFrame ?? true) {
          _fail('Call page failed to load (${e.errorCode} ${e.description})');
        }
      },
    ));
    final platform = _c.platform;
    if (platform is AndroidWebViewController) {
      // Let the caller's audio play without a tap inside the page
      platform.setMediaPlaybackRequiresUserGesture(false);
    }
    WebCallBridge.instance.attach(_c);
    _c.loadRequest(Uri.parse(
        '${AppConstants.webCallPageUrl}?v=1&r=${widget.requestId}'));
  }

  void _onMessage(String raw) {
    Map<String, dynamic> msg;
    try {
      msg = jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return;
    }
    final calls = ref.read(incomingCallProvider.notifier);
    switch (msg['type']) {
      case 'ready':
        _startCall();
      case 'connected':
        calls.onWebConnected(widget.requestId);
      case 'remoteLeft':
        calls.hangUp(reason: 'web-remote-left');
      case 'error':
        _fail(msg['message']?.toString() ?? 'Call error');
      case 'ended':
        WebCallBridge.instance.onPageEnded();
      case 'log':
        debugPrint('[WebCall page] ${msg['message']}');
    }
  }

  void _startCall() {
    if (_started) return;
    _started = true;
    final s = widget.session;
    final cfg = {
      'appId': s.appId > 0 ? s.appId : AppConstants.zegoAppId,
      'roomId': s.roomId,
      'token': s.token,
      'userId': s.userId.isNotEmpty ? s.userId : 'admin',
      'streamId': '${s.roomId}_admin_audio',
    };
    _c.runJavaScript('window.appCall.start(${jsonEncode(cfg)})');
  }

  void _fail(String message) {
    ref.read(incomingCallProvider.notifier).onWebFailed(widget.requestId, message);
  }

  @override
  void dispose() {
    WebCallBridge.instance.detach(_c);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => WebViewWidget(controller: _c);
}
