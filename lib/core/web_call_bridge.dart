import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// Talks to the hidden WebView that runs the call audio (app_call.html).
/// The WebView widget (WebCallHost) attaches its controller here; the call
/// provider uses this to mute / end the web call.
class WebCallBridge {
  WebCallBridge._();
  static final WebCallBridge instance = WebCallBridge._();

  WebViewController? _controller;
  Completer<void>? _ended;

  void attach(WebViewController c) => _controller = c;

  void detach(WebViewController c) {
    if (identical(_controller, c)) _controller = null;
  }

  /// Page told us it finished leaving the room.
  void onPageEnded() {
    final e = _ended;
    if (e != null && !e.isCompleted) e.complete();
  }

  /// Leave the ZEGO room cleanly (so the web user sees the hang-up at once).
  /// Waits up to 3 s for the page to confirm.
  Future<void> end() async {
    final c = _controller;
    if (c == null) return;
    _ended = Completer<void>();
    try {
      await c.runJavaScript('window.appCall && window.appCall.end()');
      await _ended!.future.timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('[WebCall] end: $e');
    }
  }

  Future<void> setMute(bool muted) async {
    try {
      await _controller
          ?.runJavaScript('window.appCall && window.appCall.setMute($muted)');
    } catch (e) {
      debugPrint('[WebCall] mute: $e');
    }
  }
}
