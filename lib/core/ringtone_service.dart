import 'dart:async';
import 'package:flutter/services.dart';

/// Plays system ringtone + vibration for incoming calls.
/// Uses a MethodChannel to call native Android RingtoneManager.
/// Falls back to repeated vibration if ringtone unavailable.
class RingtoneService {
  RingtoneService._();
  static final RingtoneService instance = RingtoneService._();

  static const _channel = MethodChannel('com.astrobhushan.admin/ringtone');

  bool _playing = false;
  Timer? _vibTimer;

  /// Start ringing — loops until [stop()] is called.
  Future<void> start() async {
    if (_playing) return;
    _playing = true;
    try {
      await _channel.invokeMethod('startRingtone');
    } catch (_) {
      // Fallback: vibrate loop via Dart (no native method available)
      _startVibrationLoop();
    }
  }

  /// Stop ringing immediately.
  Future<void> stop() async {
    if (!_playing) return;
    _playing = false;
    _vibTimer?.cancel();
    _vibTimer = null;
    try {
      await _channel.invokeMethod('stopRingtone');
    } catch (_) {}
  }

  void _startVibrationLoop() {
    // Vibrate every 1.5s as fallback
    _vibTimer = Timer.periodic(const Duration(milliseconds: 1500), (_) async {
      if (!_playing) return;
      try {
        await _channel.invokeMethod('vibrate');
      } catch (_) {}
    });
  }
}
