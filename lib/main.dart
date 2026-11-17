import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:permission_handler/permission_handler.dart';
import 'core/app_theme.dart';
import 'core/fcm_service.dart';
import 'core/router.dart';
import 'widgets/no_internet_banner.dart';
import 'widgets/web_call_host.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));

  await Firebase.initializeApp();

  runApp(const ProviderScope(child: AstroBhushanApp()));
}

class AstroBhushanApp extends ConsumerWidget {
  const AstroBhushanApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'Astro Bhushan Admin',
      theme: AppTheme.light,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
      builder: (context, child) => _AppInitializer(
        child: WebCallHost(
          child: NoInternetBanner(
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );
  }
}

/// Initialises FCM + callkit + requests all required permissions exactly once.
class _AppInitializer extends ConsumerStatefulWidget {
  final Widget child;
  const _AppInitializer({required this.child});

  @override
  ConsumerState<_AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends ConsumerState<_AppInitializer>
    with WidgetsBindingObserver {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_ready) {
      _ready = true;
      _init();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // When app comes to foreground, check for missed callkit actions
    if (state == AppLifecycleState.resumed) {
      _checkCallkitLaunch();
    }
  }

  Future<void> _init() async {
    // 1. Request all permissions upfront on first launch
    await _requestPermissions();

    // 2. Check for call that arrived while app was killed
    await _checkCallkitLaunch();

    // 3. Initialise FCM + callkit event listener
    FcmService.instance.init(ref).catchError((_) {});
  }

  /// Request all permissions the app needs.
  Future<void> _requestPermissions() async {
    final statuses = await [
      Permission.microphone,
      Permission.camera,
      Permission.photos,
      Permission.storage,
      Permission.notification,
      Permission.phone,          // needed for MANAGE_OWN_CALLS
    ].request();
    debugPrint('[Permissions] $statuses');

    // Android 14+: check USE_FULL_SCREEN_INTENT permission
    // flutter_callkit_incoming handles this internally, but we guide user
    await _checkFullScreenIntentPermission();
  }

  Future<void> _checkFullScreenIntentPermission() async {
    try {
      await FlutterCallkitIncoming.requestNotificationPermission({
        'rationaleMessagePermission':
            'Astro Bhushan needs notification permission to show incoming call alerts.',
        'postNotificationMessageRequired':
            'Notification permission is required. Please enable it in Settings.',
      });
    } catch (_) {}

    // Android 14+: showing the incoming-call screen over the lock screen needs
    // the "full-screen notifications" permission, which only the user can turn
    // on (system settings page). Without it the phone still rings, but only a
    // heads-up notification shows. Ask when it is off, at most once a day.
    try {
      if (await FlutterCallkitIncoming.canUseFullScreenIntent()) return;
      const storage = FlutterSecureStorage();
      const key = 'fsi_permission_last_asked';
      final last = int.tryParse(await storage.read(key: key) ?? '') ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (now - last < const Duration(hours: 24).inMilliseconds) return;
      await storage.write(key: key, value: '$now');
      await FlutterCallkitIncoming.requestFullIntentPermission();
    } catch (e) {
      debugPrint('[Permissions] full-screen intent check failed: $e');
    }
  }

  /// Pick up a call that was accepted on the callkit screen while the app was
  /// killed or in background. Does not reset anything (a reset here used to
  /// wipe the live call every time the app came to the foreground).
  Future<void> _checkCallkitLaunch() async {
    await FcmService.instance.recoverAcceptedCalls(ref);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
