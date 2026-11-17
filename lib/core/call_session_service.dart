import 'package:flutter/foundation.dart';
import 'package:zego_express_engine/zego_express_engine.dart';
import '../models/call_rtc.dart';
import 'call_audio_settings.dart';
import 'constants.dart';

/// Owns the ZEGO engine for the one live call.
///
/// It lives outside any widget, so the call keeps running when the admin
/// leaves the call screen, switches tabs or opens a chat. Only [disconnect]
/// stops the audio.
class CallSessionService {
  CallSessionService._();
  static final CallSessionService instance = CallSessionService._();

  bool _engineCreated = false;
  String? _roomId;
  final Set<String> _playing = {};

  bool get isConnected => _roomId != null;

  /// Fired when the caller (web user) leaves the ZEGO room.
  VoidCallback? onRemoteLeft;

  /// Join the room, publish the mic, play the caller's stream.
  /// Throws if the room login fails.
  Future<void> connect(ZegoSession session) async {
    if (_roomId != null) return; // already connected
    final appId  = session.appId > 0 ? session.appId : AppConstants.zegoAppId;
    final roomId = session.roomId;
    final userId = session.userId.isNotEmpty ? session.userId : 'admin';

    if (!_engineCreated) {
      await ZegoExpressEngine.createEngineWithProfile(ZegoEngineProfile(
        appId,
        ZegoScenario.StandardVoiceCall,
        appSign: AppConstants.zegoAppSign,
      ));
      _engineCreated = true;
    }

    ZegoExpressEngine.onRoomStreamUpdate = (rid, type, streams, _) async {
      for (final s in streams) {
        try {
          if (type == ZegoUpdateType.Add) {
            await ZegoExpressEngine.instance.startPlayingStream(s.streamID);
            _playing.add(s.streamID);
          } else {
            await ZegoExpressEngine.instance.stopPlayingStream(s.streamID);
            _playing.remove(s.streamID);
          }
        } catch (e) {
          debugPrint('[ZEGO] stream update error: $e');
        }
      }
    };

    ZegoExpressEngine.onRoomUserUpdate = (rid, type, users) {
      if (type == ZegoUpdateType.Delete &&
          users.any((u) => u.userID != userId)) {
        onRemoteLeft?.call();
      }
    };

    final config = ZegoRoomConfig.defaultConfig()
      ..isUserStatusNotify = true
      ..token = session.token;

    final result = await ZegoExpressEngine.instance
        .loginRoom(roomId, ZegoUser(userId, 'Astrologer'), config: config);
    if (result.errorCode != 0) {
      throw Exception('loginRoom failed: ${result.errorCode}');
    }
    _roomId = roomId;

    final z = ZegoExpressEngine.instance;
    await z.enableCamera(false);
    // 48 kbps mono: clear voice without choking weak mobile connections
    await z.setAudioConfig(
        ZegoAudioConfig.preset(ZegoAudioConfigPreset.StandardQuality));
    // Echo cancel / noise cut / volume control: whatever the admin picked in
    // Settings > Call Audio. Default "Auto" leaves them to the
    // StandardVoiceCall scenario (ZEGO's recommendation). Forcing AEC on with
    // no mode means Aggressive, which ZEGO says can hurt voice quality.
    try {
      await (await CallAudioSettings.load()).applyTo(z);
    } catch (e) {
      debugPrint('[ZEGO] apply audio settings failed: $e');
    }
    await z.muteMicrophone(false);
    // Earpiece by default: speaker output leaking into the mic made audio fuzzy
    await z.setAudioRouteToSpeaker(false);
    await z.startPublishingStream('${roomId}_admin_audio');
  }

  /// Apply new Call Audio settings to the live call (Settings > Save).
  Future<void> applyAudioSettings(CallAudioSettings s) async {
    if (!_engineCreated || _roomId == null) return;
    try {
      await s.applyTo(ZegoExpressEngine.instance);
    } catch (e) {
      debugPrint('[ZEGO] live apply audio settings failed: $e');
    }
  }

  Future<void> setMuted(bool muted) async {
    if (!_engineCreated) return;
    try {
      await ZegoExpressEngine.instance.muteMicrophone(muted);
    } catch (_) {}
  }

  Future<void> setSpeaker(bool on) async {
    if (!_engineCreated) return;
    try {
      await ZegoExpressEngine.instance.setAudioRouteToSpeaker(on);
    } catch (_) {}
  }

  /// Leave the room and free the engine. Safe to call more than once.
  Future<void> disconnect() async {
    onRemoteLeft = null;
    ZegoExpressEngine.onRoomStreamUpdate = null;
    ZegoExpressEngine.onRoomUserUpdate = null;
    if (!_engineCreated) return;
    try {
      for (final id in _playing) {
        await ZegoExpressEngine.instance.stopPlayingStream(id);
      }
      _playing.clear();
      await ZegoExpressEngine.instance.stopPublishingStream();
      if (_roomId != null) {
        await ZegoExpressEngine.instance.logoutRoom(_roomId!);
      }
    } catch (e) {
      debugPrint('[ZEGO] disconnect error: $e');
    }
    _roomId = null;
    try {
      await ZegoExpressEngine.destroyEngine();
    } catch (_) {}
    _engineCreated = false;
  }
}
