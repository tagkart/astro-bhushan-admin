import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:zego_express_engine/zego_express_engine.dart';

/// Echo cancel (AEC) / noise cut (ANS) level chosen in Settings.
/// `auto` = do not touch, the ZEGO voice-call scenario decides (recommended).
enum AudioLevel { auto, off, soft, medium, aggressive }

/// Volume control (AGC).
enum GainMode { auto, on, off }

/// Call audio processing options, saved on this phone.
/// Changing them needs no new APK: they are read when a call connects and
/// can also be applied to a call that is already live.
class CallAudioSettings {
  final AudioLevel echoCancel;
  final AudioLevel noiseCut;
  final GainMode volumeControl;

  const CallAudioSettings({
    this.echoCancel = AudioLevel.auto,
    this.noiseCut = AudioLevel.auto,
    this.volumeControl = GainMode.auto,
  });

  bool get isAllAuto =>
      echoCancel == AudioLevel.auto &&
      noiseCut == AudioLevel.auto &&
      volumeControl == GainMode.auto;

  static const _storage = FlutterSecureStorage();
  static const _kAec = 'call_audio_aec';
  static const _kAns = 'call_audio_ans';
  static const _kAgc = 'call_audio_agc';

  static Future<CallAudioSettings> load() async {
    try {
      final aec = await _storage.read(key: _kAec);
      final ans = await _storage.read(key: _kAns);
      final agc = await _storage.read(key: _kAgc);
      return CallAudioSettings(
        echoCancel: AudioLevel.values.asNameMap()[aec] ?? AudioLevel.auto,
        noiseCut: AudioLevel.values.asNameMap()[ans] ?? AudioLevel.auto,
        volumeControl: GainMode.values.asNameMap()[agc] ?? GainMode.auto,
      );
    } catch (_) {
      return const CallAudioSettings();
    }
  }

  Future<void> save() async {
    await _storage.write(key: _kAec, value: echoCancel.name);
    await _storage.write(key: _kAns, value: noiseCut.name);
    await _storage.write(key: _kAgc, value: volumeControl.name);
  }

  /// Push these options into the ZEGO engine. "Auto" items are left alone.
  /// Note: once a value is set during a call, the SDK cannot go back to its
  /// own automatic choice until the next call (a fresh engine).
  Future<void> applyTo(ZegoExpressEngine z) async {
    switch (echoCancel) {
      case AudioLevel.auto:
        break;
      case AudioLevel.off:
        await z.enableAEC(false);
      case AudioLevel.soft:
        await z.enableAEC(true);
        await z.setAECMode(ZegoAECMode.Soft);
      case AudioLevel.medium:
        await z.enableAEC(true);
        await z.setAECMode(ZegoAECMode.Medium);
      case AudioLevel.aggressive:
        await z.enableAEC(true);
        await z.setAECMode(ZegoAECMode.Aggressive);
    }

    switch (noiseCut) {
      case AudioLevel.auto:
        break;
      case AudioLevel.off:
        await z.enableANS(false);
      case AudioLevel.soft:
        await z.enableANS(true);
        await z.setANSMode(ZegoANSMode.Soft);
      case AudioLevel.medium:
        await z.enableANS(true);
        await z.setANSMode(ZegoANSMode.Medium);
      case AudioLevel.aggressive:
        await z.enableANS(true);
        await z.setANSMode(ZegoANSMode.Aggressive);
    }

    switch (volumeControl) {
      case GainMode.auto:
        break;
      case GainMode.on:
        await z.enableAGC(true);
      case GainMode.off:
        await z.enableAGC(false);
    }
  }
}
