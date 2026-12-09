import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'features/app_shell/app_shell.dart';
import 'features/auth/presentation/auth_gate.dart';
import 'screens/welcome_screen.dart';

const bool firebaseConfigured = bool.fromEnvironment(
  'MENTAL_ZEN_FIREBASE_CONFIGURED',
  defaultValue: false,
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (firebaseConfigured) {
    try {
      await Firebase.initializeApp();
    } catch (_) {
      runApp(const ProviderScope(child: FirebaseErrorApp()));
      return;
    }
  }

  runApp(const ProviderScope(child: MentalZenApp()));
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
      home: WelcomeScreen(onContinue: _openApplication),
    );
  }

  void _openApplication() {
    navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (context) => const AuthGate(child: MainNavigationShell()),
      ),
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
