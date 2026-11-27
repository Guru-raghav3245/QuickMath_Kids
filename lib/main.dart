import 'dart:io' show Platform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:quickmath_kids/screens/start_screen/start_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:upgrader/upgrader.dart';
import 'app_theme.dart';
import 'package:quickmath_kids/services/billing_service.dart';
import 'package:quickmath_kids/services/reminder_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Offline-first: Poppins weights are bundled in assets/google_fonts/.
  GoogleFonts.config.allowRuntimeFetching = false;
  // iPad may rotate so we can show a "use portrait" warning; everything else
  // stays portrait-locked.
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final isIPad = Platform.isIOS &&
      view.physicalSize.shortestSide / view.devicePixelRatio >= 600;
  await SystemChrome.setPreferredOrientations(isIPad
      ? DeviceOrientation.values
      : [DeviceOrientation.portraitUp, DeviceOrientation.portraitDown]);
  // Android shows reminders even while the app is open, so they are only
  // scheduled while it is in the background (no-op on iOS).
  ReminderService.onAppForeground();
  AppLifecycleListener(
    onShow: ReminderService.onAppForeground,
    onHide: ReminderService.onAppBackground,
  );
  runApp(const ProviderScope(child: MyApp()));
}

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _initializeApp();
  }

  Future<void> _initializeApp() async {
    try {
      // Wait for billing service to initialize
      final billingService = ref.read(billingServiceProvider);

      // Wait for billing service to be ready with timeout
      int attempts = 0;
      while (!billingService.isInitialized && attempts < 50) {
        // 5 second timeout
        await Future.delayed(const Duration(milliseconds: 100));
        attempts++;
      }

      if (mounted) {
        setState(() {
          _initialized = true;
        });

        // Use a small delay to ensure the UI updates before navigation
        await Future.delayed(const Duration(milliseconds: 100));

        if (mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (context) => const StartScreen(),
            ),
          );
        }
      }
    } catch (e) {
      // If anything fails, still navigate to home screen
      if (mounted) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (context) => const StartScreen(),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDarkMode = ref.watch(darkModeProvider);
    final theme = AppTheme.getTheme(ref, isDarkMode, context);

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Use a fallback if the image fails to load
            _buildLogo(theme),
            const SizedBox(height: 30),
            SizedBox(
              width: 200,
              child: LinearProgressIndicator(
                backgroundColor: Colors.grey[300],
                valueColor: AlwaysStoppedAnimation<Color>(
                  theme.colorScheme.primary,
                ),
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
            const SizedBox(height: 15),
            Text(
              _initialized ? 'Almost ready...' : 'Loading QuickMath...',
              style: TextStyle(
                fontSize: 16,
                color: Colors.grey[600],
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLogo(ThemeData theme) {
    return Image.asset(
      'assets/QuickMath_Kids_logo.png',
      height: 120,
      width: 120,
      errorBuilder: (context, error, stackTrace) {
        // Fallback if image fails to load
        return Container(
          width: 120,
          height: 120,
          decoration: BoxDecoration(
            color: theme.colorScheme.primary.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Icon(
            Icons.calculate,
            size: 60,
            color: theme.colorScheme.primary,
          ),
        );
      },
    );
  }
}

class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDarkMode = ref.watch(darkModeProvider);

    return UpgradeAlert(
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.getTheme(ref, false, context),
        darkTheme: AppTheme.getTheme(ref, true, context),
        themeMode: isDarkMode ? ThemeMode.dark : ThemeMode.light,
        // Cap content width on iPad/tablets; phones are unaffected.
        // The app is portrait-only; warn when an iPad is rotated to landscape.
        builder: (context, child) {
          final mq = MediaQuery.of(context);
          final landscape = mq.orientation == Orientation.landscape;
          // Phone-sized hardcoded fonts are too small on tablets; scale all
          // text 1.5x there, on top of the user's system text size.
          final tabletBoost = mq.size.width >= 600 ? 1.5 : 1.0;
          return MediaQuery(
            data: mq.copyWith(
                textScaler:
                    TextScaler.linear(mq.textScaler.scale(1.0) * tabletBoost)),
            child: Stack(
              children: [
                child!,
                if (landscape)
                  const Positioned.fill(child: _LandscapeWarning()),
              ],
            ),
          );
        },
        home: const SplashScreen(),
      ),
    );
  }
}

class _LandscapeWarning extends StatelessWidget {
  const _LandscapeWarning();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: theme.scaffoldBackgroundColor,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.screen_rotation,
                  size: 72, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text(
                'Please rotate your device',
                style: theme.textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'QuickMath Kids is designed to be used in portrait mode.',
                style: theme.textTheme.bodyLarge,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
