import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:firebase_core/firebase_core.dart';

abstract final class AppEnvironment {
  static const bool production = bool.fromEnvironment(
    'MENTAL_ZEN_PRODUCTION',
    defaultValue: false,
  );

  static const String demoProjectId = 'demo-mental-zen';

  static FirebaseOptions get demoOptions => const FirebaseOptions(
    // Well-formed but fake: the Android Functions SDK rejects keys that do
    // not look like an API key, even for the emulators.
    apiKey: 'AIzaSyDemoKeyForLocalEmulatorsOnly00000',
    appId: '1:000000000000:web:demo',
    messagingSenderId: '000000000000',
    projectId: demoProjectId,
    authDomain: '$demoProjectId.firebaseapp.com',
    storageBucket: '$demoProjectId.appspot.com',
  );

  /// Override for a physical phone, e.g. with adb reverse:
  ///   adb reverse tcp:9099 tcp:9099 (and 18080, 5001), then
  ///   flutter run --dart-define=EMULATOR_HOST=127.0.0.1
  /// or the computer's LAN address.
  static const String emulatorHostOverride = String.fromEnvironment(
    'EMULATOR_HOST',
  );

  static String get emulatorHost {
    if (emulatorHostOverride.isNotEmpty) return emulatorHostOverride;
    if (kIsWeb) return '127.0.0.1';
    if (Platform.isAndroid) return '10.0.2.2';
    return '127.0.0.1';
  }

  static const int authEmulatorPort = 9099;
  static const int firestoreEmulatorPort = 18080;
  static const int functionsEmulatorPort = 5001;
}
