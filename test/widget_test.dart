import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/main.dart';

void main() {
  testWidgets('Welcome screen shows Mental Zen branding', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MentalZenApp());

    expect(find.text('Mental Zen'), findsOneWidget);
    expect(
      find.text('Your private space for mental wellness.'),
      findsOneWidget,
    );
    expect(find.byIcon(Icons.self_improvement_rounded), findsOneWidget);
  });

  testWidgets('Welcome screen does not overflow on compact screens', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MentalZenApp());

    expect(tester.takeException(), isNull);
  });

  testWidgets('Welcome continue opens protected account setup', (
    WidgetTester tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MentalZenApp());
    await tester.tap(find.text('Enter Mental Zen'));
    await tester.pumpAndSettle();

    expect(find.text('Account required'), findsOneWidget);
    expect(find.text('Firebase setup required'), findsOneWidget);
  });
}
