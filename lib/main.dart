import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'core/app_theme.dart';
import 'core/fcm_service.dart';
import 'core/router.dart';
import 'providers/calls_provider.dart';
import 'widgets/no_internet_banner.dart';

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
        child: NoInternetBanner(
          child: child ?? const SizedBox.shrink(),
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
    // This is handled by flutter_callkit_incoming on Android 14+
    // The package requests it via requestPermissions() if needed
    try {
      await FlutterCallkitIncoming.requestNotificationPermission({
        'rationaleMessagePermission':
            'Astro Bhushan needs notification permission to show incoming call alerts.',
        'postNotificationMessageRequired':
            'Notification permission is required. Please enable it in Settings.',
      });
    } catch (_) {}
  }

  /// Check if app was launched by tapping a callkit notification.
  Future<void> _checkCallkitLaunch() async {
    try {
      final calls = await FlutterCallkitIncoming.activeCalls();
      if (calls != null && calls is List && calls.isNotEmpty) {
        debugPrint('[Callkit] Active calls on launch: ${calls.length}');
        // Trigger poll to sync state
        ref.invalidate(incomingCallProvider);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
