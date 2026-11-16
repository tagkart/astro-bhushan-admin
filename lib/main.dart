import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';
import 'core/app_theme.dart';
import 'core/fcm_service.dart';
import 'core/router.dart';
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

/// Initialises FCM + requests all required permissions exactly once.
class _AppInitializer extends ConsumerStatefulWidget {
  final Widget child;
  const _AppInitializer({required this.child});

  @override
  ConsumerState<_AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends ConsumerState<_AppInitializer> {
  bool _ready = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_ready) {
      _ready = true;
      _init();
    }
  }

  Future<void> _init() async {
    // 1. Request all permissions upfront on first launch
    await _requestPermissions();

    // 2. Initialise FCM
    FcmService.instance.init(ref).catchError((_) {});
  }

  /// Request all permissions the app needs — shown once on first install.
  Future<void> _requestPermissions() async {
    await [
      Permission.microphone,        // Audio calls
      Permission.camera,            // Chat image capture
      Permission.photos,            // Chat image picker (Android 13+)
      Permission.storage,           // File upload/download (Android < 13)
      Permission.notification,      // FCM notifications (Android 13+)
    ].request();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
