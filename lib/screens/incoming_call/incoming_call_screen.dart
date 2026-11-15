import 'dart:async';
import 'package:zego_express_engine/zego_express_engine.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../api/calls_api.dart';
import '../../core/app_colors.dart';
import '../../core/app_text_styles.dart';
import '../../core/constants.dart';
import '../../core/fcm_service.dart';
import '../../models/call_rtc.dart';
import '../../providers/calls_provider.dart';

// ── Ringing screen ────────────────────────────────────────────────────────────

class IncomingCallScreen extends ConsumerStatefulWidget {
  final IncomingCallRequest request;
  const IncomingCallScreen({super.key, required this.request});

  @override
  ConsumerState<IncomingCallScreen> createState() =>
      _IncomingCallScreenState();
}

class _IncomingCallScreenState extends ConsumerState<IncomingCallScreen> {
  bool _busy = false;
  String? _localError;

  Future<void> _accept() async {
    setState(() { _busy = true; _localError = null; });
    try {
      final session = await CallsApi.instance.acceptCall(widget.request.requestId);
      if (!mounted) return;
      FcmService.instance.cancelCallNotification();
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ActiveCallScreen(
            request: widget.request,
            session: session,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      // Extract exact server error message
      String msg = e.toString();
      if (e is Exception) {
        msg = msg
          .replaceAll('Exception: ', '')
          .replaceAll('ApiException: ', '')
          .replaceAll('DioException [bad response]: ', '');
        // Try to get server JSON error
        final match = RegExp(r'"error"\s*:\s*"([^"]+)"').firstMatch(msg);
        if (match != null) msg = match.group(1)!;
      }
      setState(() { _busy = false; _localError = msg; });
    }
  }

  Future<void> _decline() async {
    setState(() { _busy = true; _localError = null; });
    try {
      await CallsApi.instance.declineCall(widget.request.requestId);
    } catch (_) {}
    FcmService.instance.cancelCallNotification();
    if (mounted) {
      // Pop back — if nothing below, go to home
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      } else {
        Navigator.of(context).pushNamedAndRemoveUntil('/', (r) => false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF1A1A2E),
      body: SafeArea(
        child: Column(
          children: [
            const Spacer(),

            // Avatar
            Container(
              width: 110,
              height: 110,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primaryLight,
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withOpacity(0.5),
                    blurRadius: 32,
                    spreadRadius: 8,
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  widget.request.name.isNotEmpty ? widget.request.name[0].toUpperCase() : '?',
                  style: AppTextStyles.displayLarge.copyWith(
                    color: AppColors.primary,
                    fontSize: 48,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),

            Text(
              widget.request.name,
              style: AppTextStyles.headlineMedium.copyWith(
                color: Colors.white,
                fontSize: 26,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              widget.request.userCode,
              style: AppTextStyles.bodyMedium.copyWith(color: Colors.white54),
            ),
            const SizedBox(height: 10),
            Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white10,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.phone, color: Colors.white70, size: 14),
                  const SizedBox(width: 6),
                  Text(
                    'Incoming Audio Call',
                    style: AppTextStyles.bodySmall
                        .copyWith(color: Colors.white70),
                  ),
                ],
              ),
            ),

            const Spacer(),

            // Pulse ring animation (center)
            const _PulseRing(),

            const Spacer(),

            // Error message (above buttons)
            if (_localError != null)
              Container(
                margin: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: AppColors.danger.withOpacity(0.9),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline,
                        color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _localError!,
                        style: AppTextStyles.bodySmall
                            .copyWith(color: Colors.white),
                      ),
                    ),
                  ],
                ),
              ),

            // Accept / Decline buttons
            Padding(
              padding:
                  const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  // Decline
                  _CallButton(
                    icon: Icons.call_end,
                    color: AppColors.danger,
                    label: 'Decline',
                    onTap: _busy ? null : _decline,
                  ),

                  // Accept — show spinner when connecting
                  _busy
                      ? Column(
                          children: [
                            Container(
                              width: 68,
                              height: 68,
                              decoration: BoxDecoration(
                                color: AppColors.success,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.success.withOpacity(0.5),
                                    blurRadius: 16,
                                  ),
                                ],
                              ),
                              child: const Padding(
                                padding: EdgeInsets.all(18),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text('Connecting…',
                                style: AppTextStyles.bodySmall
                                    .copyWith(color: Colors.white70)),
                          ],
                        )
                      : _CallButton(
                          icon: Icons.call,
                          color: AppColors.success,
                          label: 'Accept',
                          onTap: _accept,
                        ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Active call screen (ZEGOCLOUD joined) ────────────────────────────────────

class ActiveCallScreen extends ConsumerStatefulWidget {
  final IncomingCallRequest request;
  final AgoraSession session; // reusing model — fields: channel=roomId, appId, token, userId

  const ActiveCallScreen({
    super.key,
    required this.request,
    required this.session,
  });

  @override
  ConsumerState<ActiveCallScreen> createState() => _ActiveCallScreenState();
}

class _ActiveCallScreenState extends ConsumerState<ActiveCallScreen> {
  bool _engineReady = false;
  bool _muted       = false;
  bool _speakerOn   = true;
  Duration _elapsed = Duration.zero;
  Timer? _timer;
  String? _remoteStreamId;

  @override
  void initState() {
    super.initState();
    _initZego();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      setState(() => _elapsed += const Duration(seconds: 1));
    });
  }

  Future<void> _initZego() async {
    final appId   = widget.session.appId > 0
        ? widget.session.appId
        : AppConstants.zegoAppId;
    final appSign = AppConstants.zegoAppSign;
    final roomId  = widget.session.roomId.isNotEmpty
        ? widget.session.roomId
        : widget.session.channel;
    final token   = widget.session.token;
    // Admin userID — must match what server passed to ZegoToken::generate
    final userId  = widget.session.userId.isNotEmpty
        ? widget.session.userId
        : 'admin';

    try {
      // Create engine with AppSign auth
      await ZegoExpressEngine.createEngineWithProfile(ZegoEngineProfile(
        appId,
        ZegoScenario.StandardVoiceCall,
        appSign: appSign,
      ));

      // Listen for remote streams (user/caller audio)
      ZegoExpressEngine.onRoomStreamUpdate = (rid, type, streams, _) async {
        if (type == ZegoUpdateType.Add) {
          for (final s in streams) {
            _remoteStreamId = s.streamID;
            await ZegoExpressEngine.instance.startPlayingStream(s.streamID);
          }
        } else {
          for (final s in streams) {
            await ZegoExpressEngine.instance.stopPlayingStream(s.streamID);
          }
        }
      };

      // Room state — connected means call is live
      ZegoExpressEngine.onRoomStateUpdate = (rid, state, code, _) {
        debugPrint('[ZEGO App] roomState=$state code=$code');
        if (mounted && (state == ZegoRoomState.Connected)) {
          setState(() => _engineReady = true);
        }
        if (code != 0) {
          debugPrint('[ZEGO App] ❌ Room error code: $code');
        }
      };

      // Login room using token from server
      final zegoUser = ZegoUser(userId, 'Astrologer');
      final config   = ZegoRoomConfig.defaultConfig()
        ..isUserStatusNotify = true
        ..token = token;

      final result = await ZegoExpressEngine.instance.loginRoom(
        roomId, zegoUser, config: config,
      );
      debugPrint('[ZEGO App] loginRoom result: errorCode=${result.errorCode}');

      if (result.errorCode != 0) {
        throw Exception('loginRoom failed, code: ${result.errorCode}');
      }

      // Publish admin audio — no camera
      await ZegoExpressEngine.instance.enableCamera(false);
      final streamId = '${roomId}_admin_audio';
      await ZegoExpressEngine.instance.startPublishingStream(streamId);
      debugPrint('[ZEGO App] Publishing stream: $streamId');

      // Speaker on by default
      await ZegoExpressEngine.instance.setAudioRouteToSpeaker(_speakerOn);

      if (mounted) setState(() => _engineReady = true);

    } catch (e) {
      debugPrint('[ZEGO App] _initZego error: $e');
      if (mounted) {
        setState(() => _engineReady = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Call connect failed: $e'),
          backgroundColor: Colors.red,
        ));
      }
    }
  }

    if (mounted) setState(() => _engineReady = true);
  }

  Future<void> _end() async {
    _timer?.cancel();
    try {
      if (_remoteStreamId != null) {
        await ZegoExpressEngine.instance.stopPlayingStream(_remoteStreamId!);
      }
      await ZegoExpressEngine.instance.stopPublishingStream();
      await ZegoExpressEngine.instance.logoutRoom(
        widget.session.roomId.isNotEmpty
            ? widget.session.roomId
            : widget.session.channel,
      );
      await ZegoExpressEngine.destroyEngine();
    } catch (_) {}
    try {
      await CallsApi.instance.endCall(widget.request.requestId);
    } catch (_) {}
    FcmService.instance.cancelCallNotification();
    if (mounted) {
      Navigator.of(context).popUntil(
          (route) => route.isFirst || route.settings.name == '/chats');
    }
  }

  String _formatElapsed() {
    final m = _elapsed.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = _elapsed.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  void dispose() {
    _timer?.cancel();
    ZegoExpressEngine.onRoomStreamUpdate = null;
    ZegoExpressEngine.onRoomStateUpdate  = null;
    ZegoExpressEngine.destroyEngine().catchError((_) {});
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: const Color(0xFF1A1A2E),
        body: SafeArea(
          child: Column(
            children: [
              const Spacer(),

              // Avatar
              Container(
                width: 100,
                height: 100,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primaryLight,
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.success.withOpacity(0.4),
                      blurRadius: 24,
                      spreadRadius: 6,
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    widget.request.name.isNotEmpty
                        ? widget.request.name[0].toUpperCase()
                        : '?',
                    style: AppTextStyles.displayLarge.copyWith(
                      color: AppColors.primary,
                      fontSize: 44,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),

              Text(
                widget.request.name,
                style: AppTextStyles.headlineMedium
                    .copyWith(color: Colors.white, fontSize: 24),
              ),
              const SizedBox(height: 6),
              Text(
                widget.request.userCode,
                style: AppTextStyles.bodySmall.copyWith(color: Colors.white54),
              ),
              const SizedBox(height: 14),

              // Timer
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 300),
                child: _engineReady
                    ? Text(
                        _formatElapsed(),
                        key: ValueKey(_elapsed.inSeconds),
                        style: const TextStyle(
                          color: AppColors.success,
                          fontSize: 32,
                          fontWeight: FontWeight.w700,
                          fontFamily: 'Poppins',
                        ),
                      )
                    : const Text(
                        'Connecting…',
                        style: TextStyle(
                          color: Colors.white54,
                          fontSize: 16,
                          fontFamily: 'Poppins',
                        ),
                      ),
              ),

              const Spacer(),

              // Controls row
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    // Mute
                    _ControlButton(
                      icon: _muted ? Icons.mic_off : Icons.mic,
                      label: _muted ? 'Unmute' : 'Mute',
                      color: _muted ? Colors.white24 : Colors.white12,
                      onTap: () async {
                        setState(() => _muted = !_muted);
                        await ZegoExpressEngine.instance.muteMicrophone(_muted);
                      },
                    ),
                    // Speaker
                    _ControlButton(
                      icon: _speakerOn ? Icons.volume_up : Icons.volume_off,
                      label: _speakerOn ? 'Speaker' : 'Earpiece',
                      color: Colors.white12,
                      onTap: () async {
                        setState(() => _speakerOn = !_speakerOn);
                        await ZegoExpressEngine.instance.setAudioRouteToSpeaker(_speakerOn);
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 32),

              // End call
              _CallButton(
                icon: Icons.call_end,
                color: AppColors.danger,
                label: 'End Call',
                onTap: _end,
              ),
              const SizedBox(height: 48),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Shared UI components ──────────────────────────────────────────────────────

class _CallButton extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final VoidCallback? onTap;

  const _CallButton({
    required this.icon,
    required this.color,
    required this.label,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: onTap,
          child: Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withOpacity(0.5),
                  blurRadius: 16,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
        ),
        const SizedBox(height: 8),
        Text(label,
            style:
                AppTextStyles.bodySmall.copyWith(color: Colors.white70)),
      ],
    );
  }
}

class _ControlButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ControlButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
          const SizedBox(height: 6),
          Text(label,
              style:
                  AppTextStyles.caption.copyWith(color: Colors.white70)),
        ],
      ),
    );
  }
}

// ── Pulse ring animation ──────────────────────────────────────────────────────

class _PulseRing extends StatefulWidget {
  const _PulseRing();

  @override
  State<_PulseRing> createState() => _PulseRingState();
}

class _PulseRingState extends State<_PulseRing>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _scale;
  late Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
    _scale = Tween<double>(begin: 0.8, end: 1.6).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut),
    );
    _opacity = Tween<double>(begin: 0.6, end: 0.0).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Stack(
        alignment: Alignment.center,
        children: [
          Transform.scale(
            scale: _scale.value,
            child: Opacity(
              opacity: _opacity.value,
              child: Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.success, width: 3),
                ),
              ),
            ),
          ),
          Container(
            width: 60,
            height: 60,
            decoration: const BoxDecoration(
              color: AppColors.success,
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.phone, color: Colors.white, size: 28),
          ),
        ],
      ),
    );
  }
}
