import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/app_theme.dart';
import 'core/fcm_service.dart';
import 'core/router.dart';
import 'widgets/no_internet_banner.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Portrait only
  await SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
  ]);

  // Transparent status bar with light icons (AppBar is maroon)
  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarIconBrightness: Brightness.light,
  ));

  // Firebase must be initialised before anything else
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
      builder: (context, child) => _FcmInitializer(
        child: NoInternetBanner(
          child: child ?? const SizedBox.shrink(),
        ),
      ),
    );
  }
}

/// Initialises FCM exactly once after the widget tree is live.
class _FcmInitializer extends ConsumerStatefulWidget {
  final Widget child;
  const _FcmInitializer({required this.child});

  @override
  ConsumerState<_FcmInitializer> createState() => _FcmInitializerState();
}

class _FcmInitializerState extends ConsumerState<_FcmInitializer> {
  bool _fcmReady = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_fcmReady) {
      _fcmReady = true;
      // Fire-and-forget; FCM failure is non-fatal
      FcmService.instance.init(ref).catchError((_) {});
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
