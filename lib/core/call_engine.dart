import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Which audio engine runs a call.
///  web    = hidden WebView running the website's ZEGO web code (default:
///           web <-> web calls sound clear)
///  native = ZEGO Flutter SDK inside the app (old way, kept as fallback)
enum CallEngine { web, native }

class CallEnginePref {
  static const _storage = FlutterSecureStorage();
  static const _key = 'call_engine';

  static Future<CallEngine> load() async {
    try {
      final v = await _storage.read(key: _key);
      return CallEngine.values.asNameMap()[v] ?? CallEngine.web;
    } catch (_) {
      return CallEngine.web;
    }
  }

  static Future<void> save(CallEngine e) =>
      _storage.write(key: _key, value: e.name);
}

/// Phone audio routing for WebView calls (MainActivity "audio" channel).
class NativeAudio {
  static const _ch = MethodChannel('com.astrobhushan.admin/audio');

  /// Call mode + earpiece.
  static Future<void> startCall() async {
    try { await _ch.invokeMethod('startCall'); } catch (_) {}
  }

  static Future<void> setSpeaker(bool on) async {
    try { await _ch.invokeMethod('setSpeaker', {'on': on}); } catch (_) {}
  }

  /// Back to normal media mode.
  static Future<void> endCall() async {
    try { await _ch.invokeMethod('endCall'); } catch (_) {}
  }
}
