import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'features/app_shell/app_shell.dart';
import 'features/auth/presentation/auth_gate.dart';
import 'screens/welcome_screen.dart';

void main() {
  runApp(const ProviderScope(child: MentalZenApp()));
}

class MentalZenApp extends StatelessWidget {
  const MentalZenApp({super.key});
  static final GlobalKey<NavigatorState> _navigatorKey =
      GlobalKey<NavigatorState>();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Mental Zen',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      home: WelcomeScreen(onContinue: _openApplication),
    );
  }

  void _openApplication() {
    _navigatorKey.currentState?.push(
      MaterialPageRoute<void>(
        builder: (context) => const AuthGate(child: MainNavigationShell()),
      ),
    );
  }
}
