// Firebase client configuration for project mental-zen-desihackers.
// Equivalent to the file `flutterfire configure` generates. These values
// identify the Firebase project; they are not secrets. Access to data is
// enforced by firestore.rules. Cloud Storage is not used: export is built
// on the device and shared through the system share sheet.
// ignore_for_file: type=lint
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      default:
        throw UnsupportedError(
          'DefaultFirebaseOptions are configured for Android and web only.',
        );
    }
  }

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyDT4JOAXSEbx3QaZlOdqe3HN7E_uzD5eeM',
    appId: '1:956622922078:web:34d0f3bb9fcfe4d582efcf',
    messagingSenderId: '956622922078',
    projectId: 'mental-zen-desihackers',
    authDomain: 'mental-zen-desihackers.firebaseapp.com',
    storageBucket: 'mental-zen-desihackers.firebasestorage.app',
    measurementId: 'G-JJZ4LMKFJS',
  );

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCdpxPeY8uBiTN3bb6a8ggGWwro0YiT_N8',
    appId: '1:956622922078:android:07f892bfa515645482efcf',
    messagingSenderId: '956622922078',
    projectId: 'mental-zen-desihackers',
    storageBucket: 'mental-zen-desihackers.firebasestorage.app',
  );
}
