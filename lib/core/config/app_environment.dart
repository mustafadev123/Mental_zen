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
    apiKey: 'demo-api-key',
    appId: '1:000000000000:web:demo',
    messagingSenderId: '000000000000',
    projectId: demoProjectId,
    authDomain: '$demoProjectId.firebaseapp.com',
    storageBucket: '$demoProjectId.appspot.com',
  );

  static String get emulatorHost {
    if (kIsWeb) return '127.0.0.1';
    if (Platform.isAndroid) return '10.0.2.2';
    return '127.0.0.1';
  }

  static const int authEmulatorPort = 9099;
  static const int firestoreEmulatorPort = 18080;
  static const int storageEmulatorPort = 9199;
  static const int functionsEmulatorPort = 5001;
}
