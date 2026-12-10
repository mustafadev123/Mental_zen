import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_remote_config/firebase_remote_config.dart';

import '../../domain/models/app_config.dart';
import '../../domain/services/telemetry.dart';

class FirebaseAppAnalytics implements AppAnalytics {
  FirebaseAppAnalytics(this._analytics);

  final FirebaseAnalytics _analytics;

  @override
  Future<void> log(AppEvent event) async {
    try {
      await _analytics.logEvent(name: event.id);
    } catch (_) {
      // Analytics must never break a feature.
    }
  }
}

class FirebaseCrashReporter implements CrashReporter {
  FirebaseCrashReporter(this._crashlytics);

  final FirebaseCrashlytics _crashlytics;

  @override
  Future<void> record(Object error, StackTrace? stack, {bool fatal = false}) =>
      _crashlytics.recordError(
        ScrubbedError(error),
        stack,
        reason: 'message removed',
        fatal: fatal,
        printDetails: false,
      );
}

/// Remote Config with the shipped defaults; activates the last fetched
/// values at once and listens for real-time updates.
class RemoteConfigSource {
  RemoteConfigSource(this._config);

  final FirebaseRemoteConfig _config;

  AppConfig _current() => AppConfig.fromValues(
    modelEnabled: _config.getBool(AppConfig.keyModelEnabled),
    minScore: _config.getDouble(AppConfig.keyMinScore),
    minEntries: _config.getInt(AppConfig.keyMinEntries),
  );

  Stream<AppConfig> watch() async* {
    try {
      await _config.setDefaults(AppConfig.defaults.toDefaults());
      await _config.setConfigSettings(
        RemoteConfigSettings(
          fetchTimeout: const Duration(seconds: 10),
          minimumFetchInterval: const Duration(hours: 1),
        ),
      );
      await _config.activate();
      yield _current();
      await _config.fetchAndActivate();
      yield _current();
    } catch (_) {
      // Offline or not configured: the defaults stand.
      yield _current();
    }
    try {
      await for (final _ in _config.onConfigUpdated) {
        await _config.activate();
        yield _current();
      }
    } catch (_) {}
  }
}
