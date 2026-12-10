import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/services/key_vault.dart';
import '../../privacy/application/key_providers.dart';
import '../../privacy/presentation/passphrase_screens.dart';
import '../application/auth_providers.dart';
import 'onboarding_screen.dart';
import 'sign_in_screen.dart';

/// Routes between Sign In, first-run onboarding and the app:
/// signed out → Sign In; signed in without a profile → onboarding; a
/// device without the journal key but with a passphrase backup → restore;
/// otherwise → [child].
class AuthGate extends ConsumerWidget {
  const AuthGate({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(firebaseReadyProvider)) {
      return const FirebaseSetupScreen();
    }

    final auth = ref.watch(authStateProvider);
    return auth.when(
      loading: () => const LoadingScreen(),
      error: (_, _) => const AuthenticationErrorScreen(),
      data: (user) {
        if (user == null) return const SignInScreen();
        final profile = ref.watch(userProfileProvider);
        return profile.when(
          loading: () => const LoadingScreen(),
          error: (_, _) => AuthenticationErrorScreen(
            onRetry: () => ref.invalidate(userProfileProvider),
          ),
          data: (value) =>
              value == null ? const OnboardingScreen() : _KeyGate(child: child),
        );
      },
    );
  }
}

class _KeyGate extends ConsumerWidget {
  const _KeyGate({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(keyStatusProvider);
    return status.when(
      // Keep showing the app while the status reloads after a change.
      skipLoadingOnReload: true,
      loading: () => const LoadingScreen(),
      error: (_, _) => AuthenticationErrorScreen(
        onRetry: () => ref.invalidate(keyStatusProvider),
      ),
      data: (value) =>
          value == KeyStatus.needsRestore ? const RestoreKeyScreen() : child,
    );
  }
}

class FirebaseSetupScreen extends StatelessWidget {
  const FirebaseSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Account required')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.cloud_off_outlined,
                      size: 48,
                      color: AppTheme.periwinkle,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Firebase setup required',
                      style: Theme.of(context).textTheme.headlineSmall,
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Mental Zen has not been given a Firebase project '
                      'configuration. Private account screens remain protected '
                      'until FlutterFire configuration is completed.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class LoadingScreen extends StatelessWidget {
  const LoadingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: CircularProgressIndicator(semanticsLabel: 'Loading Mental Zen'),
      ),
    );
  }
}

class AuthenticationErrorScreen extends StatelessWidget {
  const AuthenticationErrorScreen({super.key, this.onRetry});

  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 56, color: AppTheme.error),
              const SizedBox(height: 16),
              Text(
                'Couldn\'t load your account',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 12),
              const Text(
                'Check your connection and try again.',
                textAlign: TextAlign.center,
              ),
              if (onRetry != null) ...[
                const SizedBox(height: 16),
                FilledButton(onPressed: onRetry, child: const Text('Retry')),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
