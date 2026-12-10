import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/features/resources/presentation/crisis_support_screen.dart';
import 'package:mental_zen/features/resources/presentation/resource_card.dart';

Widget _app({double textScale = 1}) => MaterialApp(
  theme: AppTheme.dark,
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(context)
        .copyWith(textScaler: TextScaler.linear(textScale)),
    child: child!,
  ),
  home: const CrisisSupportScreen(),
);

void _setSize(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  test('helplines use the right numbers and links', () {
    final uris = [
      for (final line in Helplines.all)
        for (final action in line.actions) action.uri.toString(),
    ];
    expect(
      uris,
      containsAll([
        'tel:911',
        'tel:988',
        'sms:988',
        'https://chat.988lifeline.org/',
        'sms:741741?body=HOME',
        'https://findahelpline.com/',
      ]),
    );
  });

  testWidgets('lists every helpline and the disclosure', (tester) async {
    _setSize(tester, const Size(400, 1600));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    for (final line in Helplines.all) {
      expect(find.text(line.name), findsOneWidget);
    }
    expect(find.text('Call 988'), findsOneWidget);
    expect(find.text('Text HOME'), findsOneWidget);
    expect(find.text(ResourceDisclosure.text), findsOneWidget);
    expect(
      find.text('Source: University of Rochester Medical Center'),
      findsOneWidget,
    );
  });

  testWidgets('grounding steps through 5-4-3-2-1 and back', (tester) async {
    _setSize(tester, const Size(400, 1600));
    await tester.pumpWidget(_app());
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 5'), findsOneWidget);
    expect(find.text('5 things you can see'), findsOneWidget);
    expect(find.text('Back'), findsNothing);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.text('4 things you can feel'), findsOneWidget);

    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    expect(find.text('5 things you can see'), findsOneWidget);

    for (var i = 0; i < 4; i++) {
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
    }
    expect(find.text('1 things you can taste'), findsNothing);
    expect(find.text('1 thing you can taste'), findsOneWidget);
    await tester.tap(find.text('Finish'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Well done'), findsOneWidget);

    await tester.tap(find.text('Start again'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 5'), findsOneWidget);
  });

  testWidgets('fits a small phone at 2x text', (tester) async {
    _setSize(tester, const Size(320, 640));
    await tester.pumpWidget(_app(textScale: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
