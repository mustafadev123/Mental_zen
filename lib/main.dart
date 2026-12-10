import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'core/config/app_environment.dart';
import 'data/services/firebase_telemetry.dart';
import 'domain/services/telemetry.dart';
import 'core/routing/app_routes.dart';
import 'features/app_lock/presentation/app_lock_gate.dart';
import 'features/app_shell/app_shell.dart';
import 'features/auth/presentation/auth_gate.dart';
import 'firebase_options.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  try {
    await Firebase.initializeApp(
      options: AppEnvironment.production
          ? DefaultFirebaseOptions.currentPlatform
          : AppEnvironment.demoOptions,
    );
  } catch (_) {
    runApp(const ProviderScope(child: FirebaseErrorApp()));
    return;
  }

  // Offline persistence: entries and check-ins written offline are kept in
  // the local cache and synced once when the connection returns.
  FirebaseFirestore.instance.settings = const Settings(
    persistenceEnabled: true,
    cacheSizeBytes: Settings.CACHE_SIZE_UNLIMITED,
  );

  if (AppEnvironment.production) {
    _reportCrashes(FirebaseCrashReporter(FirebaseCrashlytics.instance));
  } else {
    // No Analytics or Crashlytics outside the production build.
    try {
      await FirebaseAnalytics.instance.setAnalyticsCollectionEnabled(false);
      await FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(false);
    } catch (_) {}
    final host = AppEnvironment.emulatorHost;
    // FlutterFire maps 127.0.0.1 to 10.0.2.2 (the Android emulator) unless
    // told not to; an explicit EMULATOR_HOST (adb reverse) is used as is.
    final mapHost = AppEnvironment.emulatorHostOverride.isEmpty;
    await FirebaseAuth.instance.useAuthEmulator(
      host,
      AppEnvironment.authEmulatorPort,
      automaticHostMapping: mapHost,
    );
    FirebaseFirestore.instance.useFirestoreEmulator(
      host,
      AppEnvironment.firestoreEmulatorPort,
      automaticHostMapping: mapHost,
    );
    FirebaseFunctions.instance.useFunctionsEmulator(
      host,
      AppEnvironment.functionsEmulatorPort,
      automaticHostMapping: mapHost,
    );
  }

  runApp(const ProviderScope(child: MentalZenApp()));
}

/// Uncaught errors go to Crashlytics with their message removed, so entry
/// text that ends up in an exception never leaves the device.
void _reportCrashes(CrashReporter reporter) {
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    unawaited(reporter.record(details.exception, details.stack, fatal: true));
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    unawaited(reporter.record(error, stack, fatal: true));
    return true;
  };
}

class MentalZenApp extends StatelessWidget {
  const MentalZenApp({super.key});

  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      title: 'Mental Zen',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      // App lock sits above the navigator so it also covers pushed screens.
      builder: (context, child) =>
          AppLockGate(child: child ?? const SizedBox.shrink()),
      // Navigation map: start at Sign In (or onboarding on first run), then
      // Today. The gate swaps screens as the auth state changes.
      home: const AuthGate(child: MainNavigationShell()),
    );
  }
}

class FirebaseErrorApp extends StatelessWidget {
  const FirebaseErrorApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Mental Zen',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: const Padding(
              padding: EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 72,
                    color: AppTheme.periwinkle,
                  ),
                  SizedBox(height: 24),
                  Text(
                    'Mental Zen',
                    style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold),
                  ),
                  SizedBox(height: 16),
                  Text(
                    'Firebase configuration unavailable.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  SizedBox(height: 12),
                  Text(
                    'The application could not connect to the backend. '
                    'Verify Firebase configuration and restart the application.',
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
