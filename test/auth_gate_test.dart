import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/features/auth/presentation/auth_gate.dart';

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
}
