/// Authentication failure mapped to the form field it belongs to, so the
/// sign-in screen can show the message under that field.
enum AuthField { email, password, general }

class AuthFailure implements Exception {
  const AuthFailure(this.message, {this.field = AuthField.general});

  final String message;
  final AuthField field;

  @override
  String toString() => message;
}

/// Thrown when the user closes the Google account picker. Not an error.
class AuthCancelled implements Exception {
  const AuthCancelled();
}

abstract interface class AuthRepository {
  Future<void> signInWithEmail(String email, String password);
  Future<void> createAccount(String email, String password);
  Future<void> sendPasswordReset(String email);
  Future<void> signInWithGoogle();
  Future<void> signOut();
}
