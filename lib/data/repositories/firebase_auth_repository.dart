import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../domain/repositories/auth_repository.dart';

class FirebaseAuthRepository implements AuthRepository {
  FirebaseAuthRepository(this._auth, {GoogleSignIn? googleSignIn})
    : _googleSignIn = googleSignIn ?? GoogleSignIn.instance;

  final FirebaseAuth _auth;
  final GoogleSignIn _googleSignIn;
  static Future<void>? _googleInit;

  @override
  Future<void> signInWithEmail(String email, String password) => _guard(
    () => _auth.signInWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<void> createAccount(String email, String password) => _guard(
    () =>
        _auth.createUserWithEmailAndPassword(email: email, password: password),
  );

  @override
  Future<void> sendPasswordReset(String email) =>
      _guard(() => _auth.sendPasswordResetEmail(email: email));

  @override
  Future<void> signInWithGoogle() async {
    if (kIsWeb) {
      await _guard(() => _auth.signInWithPopup(GoogleAuthProvider()));
      return;
    }
    try {
      await (_googleInit ??= _googleSignIn.initialize());
      if (!_googleSignIn.supportsAuthenticate()) {
        throw const AuthFailure(
          'Google sign-in is not available on this device.',
        );
      }
      final account = await _googleSignIn.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) {
        throw const AuthFailure('Google sign-in did not return a token.');
      }
      await _guard(
        () => _auth.signInWithCredential(
          GoogleAuthProvider.credential(idToken: idToken),
        ),
      );
    } on GoogleSignInException catch (error) {
      if (error.code == GoogleSignInExceptionCode.canceled) {
        throw const AuthCancelled();
      }
      throw const AuthFailure('Google sign-in could not be completed.');
    }
  }

  @override
  Future<void> signOut() async {
    if (!kIsWeb && _googleInit != null) {
      try {
        await _googleSignIn.signOut();
      } catch (_) {
        // Firebase sign-out below is what ends the session.
      }
    }
    await _auth.signOut();
  }

  Future<void> _guard(Future<Object?> Function() action) async {
    try {
      await action();
    } on FirebaseAuthException catch (error) {
      throw mapAuthError(error.code);
    }
  }

  /// Maps Firebase error codes to a message and the field it belongs to.
  static AuthFailure mapAuthError(String code) => switch (code) {
    'invalid-email' => const AuthFailure(
      'Enter a valid email address.',
      field: AuthField.email,
    ),
    'user-not-found' => const AuthFailure(
      'No account exists for this email.',
      field: AuthField.email,
    ),
    'email-already-in-use' => const AuthFailure(
      'An account already exists for this email.',
      field: AuthField.email,
    ),
    'wrong-password' || 'invalid-credential' => const AuthFailure(
      'Incorrect password. Try again or reset it.',
      field: AuthField.password,
    ),
    'weak-password' => const AuthFailure(
      'Choose a stronger password.',
      field: AuthField.password,
    ),
    'user-disabled' => const AuthFailure('This account is disabled.'),
    'too-many-requests' => const AuthFailure(
      'Too many attempts. Try again later.',
    ),
    'network-request-failed' => const AuthFailure(
      'No connection. Check your network and try again.',
    ),
    'popup-closed-by-user' ||
    'cancelled-popup-request' => const AuthFailure('Sign-in was cancelled.'),
    _ => const AuthFailure('Authentication could not be completed.'),
  };
}
