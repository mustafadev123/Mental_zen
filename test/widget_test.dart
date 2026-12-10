import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mental_zen/main.dart';

void main() {
  testWidgets('without Firebase the app shows the setup screen, not data', (
    tester,
  ) async {
    await tester.pumpWidget(const ProviderScope(child: MentalZenApp()));

    expect(find.text('Firebase setup required'), findsOneWidget);
    expect(find.text('Today'), findsNothing);
  });
}
