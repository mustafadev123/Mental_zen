import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/repositories/auth_repository.dart';
import '../application/auth_providers.dart';

/// Screen 1: Sign In. Email/password or Google. Errors appear under the field
/// that caused them and the email is kept, so only the password is retyped.
class SignInScreen extends ConsumerStatefulWidget {
  const SignInScreen({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _obscurePassword = true;
  bool _creating = false;
  bool _loading = false;
  String? _emailError;
  String? _passwordError;
  String? _message;
  bool _messageIsError = true;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  void _clearErrors() {
    _emailError = null;
    _passwordError = null;
    _message = null;
  }

  Future<void> _run(Future<void> Function(AuthRepository repo) action) async {
    setState(() {
      _loading = true;
      _clearErrors();
    });
    try {
      await action(ref.read(authRepositoryProvider));
    } on AuthCancelled {
      // The user closed the account picker; nothing to report.
    } on AuthFailure catch (failure) {
      if (!mounted) return;
      setState(() {
        switch (failure.field) {
          case AuthField.email:
            _emailError = failure.message;
          case AuthField.password:
            _passwordError = failure.message;
            _passwordController.clear();
          case AuthField.general:
            _message = failure.message;
            _messageIsError = true;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _message = 'Authentication failed. Please try again.';
        _messageIsError = true;
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    _run(
      (repo) => _creating
          ? repo.createAccount(email, password)
          : repo.signInWithEmail(email, password),
    );
  }

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();
    if (!_looksLikeEmail(email)) {
      setState(() {
        _clearErrors();
        _emailError = 'Enter your email first, then tap Forgot password.';
      });
      return;
    }
    await _run((repo) => repo.sendPasswordReset(email));
    if (mounted && _emailError == null && _message == null) {
      setState(() {
        _message = 'Password reset email sent to $email.';
        _messageIsError = false;
      });
    }
  }

  static bool _looksLikeEmail(String value) =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(value);

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Form(
                  key: _formKey,
                  // An error clears as soon as the field is fixed.
                  autovalidateMode: AutovalidateMode.onUserInteractionIfError,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: _AppMark()),
                      const SizedBox(height: 20),
                      Text(
                        'Mental Zen',
                        textAlign: TextAlign.center,
                        style: textTheme.headlineMedium,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _creating
                            ? 'Create your private space to reflect.'
                            : 'Your private space to reflect.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall,
                      ),
                      const SizedBox(height: 32),
                      TextFormField(
                        controller: _emailController,
                        enabled: !_loading,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.next,
                        autofillHints: const [AutofillHints.email],
                        decoration: InputDecoration(
                          hintText: 'Email',
                          errorText: _emailError,
                        ),
                        validator: (value) =>
                            _looksLikeEmail(value?.trim() ?? '')
                            ? null
                            : 'Enter a valid email address.',
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passwordController,
                        enabled: !_loading,
                        obscureText: _obscurePassword,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) => _submit(),
                        autofillHints: [
                          _creating
                              ? AutofillHints.newPassword
                              : AutofillHints.password,
                        ],
                        decoration: InputDecoration(
                          hintText: 'Password',
                          errorText: _passwordError,
                          errorMaxLines: 2,
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Show password'
                                : 'Hide password',
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) => (value ?? '').length < 8
                            ? 'Password must be at least 8 characters.'
                            : null,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _loading ? null : _submit,
                        child: _loading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  semanticsLabel: 'Signing in',
                                ),
                              )
                            : Text(_creating ? 'Create account' : 'Sign in'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _loading
                            ? null
                            : () => _run((repo) => repo.signInWithGoogle()),
                        icon: const Icon(Icons.g_mobiledata_rounded, size: 28),
                        label: const Text('Continue with Google'),
                      ),
                      const SizedBox(height: 8),
                      // Wrap (not Row) so large text scaling never overflows.
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          if (!_creating)
                            TextButton(
                              onPressed: _loading ? null : _resetPassword,
                              child: const Text('Forgot password?'),
                            ),
                          TextButton(
                            onPressed: _loading
                                ? null
                                : () => setState(() {
                                    _creating = !_creating;
                                    _clearErrors();
                                  }),
                            child: Text(
                              _creating
                                  ? 'I have an account'
                                  : 'Create account',
                            ),
                          ),
                        ],
                      ),
                      if (_message != null) ...[
                        const SizedBox(height: 8),
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _message!,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: _messageIsError
                                  ? AppTheme.error
                                  : AppTheme.mint,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 28),
                      Text(
                        'Not a diagnostic or medical tool.',
                        textAlign: TextAlign.center,
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _AppMark extends StatelessWidget {
  const _AppMark();

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: 64,
        height: 64,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: const LinearGradient(
            colors: [AppTheme.periwinkle, AppTheme.mint],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: const Icon(
          Icons.self_improvement_rounded,
          color: AppTheme.background,
          size: 34,
        ),
      ),
    );
  }
}
