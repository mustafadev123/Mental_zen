import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/firebase_telemetry.dart';
import '../../domain/models/app_config.dart';
import '../../domain/services/telemetry.dart';
import '../config/app_environment.dart';

// Remote Config, Analytics and Crashlytics have no emulator: they run only
// in the production build. The emulator build and tests use defaults and
// no-ops.

final appConfigProvider = StreamProvider<AppConfig>((ref) {
  if (!AppEnvironment.production) return Stream.value(AppConfig.defaults);
  return RemoteConfigSource(FirebaseRemoteConfig.instance).watch();
});

/// The current config; defaults until Remote Config answers.
final currentAppConfigProvider = Provider<AppConfig>(
  (ref) => ref.watch(appConfigProvider).value ?? AppConfig.defaults,
);

final analyticsProvider = Provider<AppAnalytics>(
  (ref) => AppEnvironment.production
      ? FirebaseAppAnalytics(FirebaseAnalytics.instance)
      : const NoAnalytics(),
);

final crashReporterProvider = Provider<CrashReporter>(
  (ref) => AppEnvironment.production
      ? FirebaseCrashReporter(FirebaseCrashlytics.instance)
      : const NoCrashReporter(),
);
