import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/features/auth/presentation/auth_gate.dart';
import 'package:mental_zen/features/auth/presentation/login_screen.dart';

void main() {
  testWidgets('Firebase setup state is shown instead of private access', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(home: AuthGate(child: const Text('Private screen'))),
    );

    expect(find.text('Firebase setup required'), findsOneWidget);
    expect(find.text('Private screen'), findsNothing);
  });

  testWidgets('Login form validates email and password', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));

    await tester.tap(find.text('Sign in'));
    await tester.pump();

    expect(find.text('Enter a valid email address.'), findsOneWidget);
    expect(
      find.text('Password must be at least 8 characters.'),
      findsOneWidget,
    );
  });
}
