import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/providers/repository_providers.dart';
import 'package:mental_zen/core/routing/app_routes.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/domain/repositories/save_outcome.dart';
import 'package:mental_zen/features/resources/presentation/crisis_support_screen.dart';
import 'package:mental_zen/features/resources/presentation/resource_card.dart';
import 'package:mental_zen/features/resources/presentation/resources_screen.dart';

import '../../support/fakes.dart';

Widget _app(InMemoryResourceRepository repository, {double textScale = 1}) {
  return ProviderScope(
    overrides: [resourceRepositoryProvider.overrideWithValue(repository)],
    child: MaterialApp(
      theme: AppTheme.dark,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const Scaffold(body: ResourcesScreen()),
    ),
  );
}

void _setSize(WidgetTester tester, Size size) {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  late InMemoryResourceRepository repository;

  setUp(() => repository = InMemoryResourceRepository());

  testWidgets('browse shows every resource, crisis first, with disclosure', (
    tester,
  ) async {
    _setSize(tester, const Size(400, 1400));
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    expect(find.text('Need support now?'), findsOneWidget);
    expect(find.byType(ResourceCard), findsNWidgets(3));
    final crisisY = tester.getTopLeft(
      find.text('988 Suicide & Crisis Lifeline'),
    );
    final breathingY = tester.getTopLeft(find.text('Box breathing'));
    expect(crisisY.dy, lessThan(breathingY.dy));
    expect(find.text('Source: Cleveland Clinic'), findsOneWidget);
    expect(find.text(ResourceDisclosure.text), findsOneWidget);
  });

  testWidgets('category chips filter, and an empty filter says so', (
    tester,
  ) async {
    _setSize(tester, const Size(400, 1400));
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Sleep'));
    expect(find.byType(ResourceCard), findsOneWidget);
    expect(find.text('Healthy sleep habits'), findsOneWidget);

    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Grounding'));
    expect(find.byType(ResourceCard), findsNothing);
    expect(find.text('Nothing here yet.'), findsOneWidget);

    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'All'));
    expect(find.byType(ResourceCard), findsNWidgets(3));
  });

  testWidgets('saving shows the item on the Saved tab', (tester) async {
    _setSize(tester, const Size(400, 1400));
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Save').at(1));
    await tester.pumpAndSettle();
    expect(repository.saved, {'box-breathing'});
    expect(find.text('Saved.'), findsOneWidget);
    expect(find.text('Saved (1)'), findsOneWidget);
    expect(find.byTooltip('Remove from saved'), findsOneWidget);

    await tester.tap(find.text('Saved (1)'));
    await tester.pumpAndSettle();
    expect(find.byType(ResourceCard), findsOneWidget);
    expect(find.text('Box breathing'), findsOneWidget);
  });

  testWidgets('offline saves say they will sync; failures are reported', (
    tester,
  ) async {
    _setSize(tester, const Size(400, 1400));
    repository.outcome = SaveOutcome.pendingSync;
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Save').first);
    await tester.pumpAndSettle();
    expect(find.text('Saved offline · will sync'), findsOneWidget);

    repository.failNext = true;
    await tester.tap(find.byTooltip('Save').first);
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn\'t update saved resources. Try again.'),
      findsOneWidget,
    );
  });

  testWidgets('Saved tab: empty state, then clear after confirming', (
    tester,
  ) async {
    _setSize(tester, const Size(400, 1400));
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Saved'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No saved resources yet'), findsOneWidget);

    await repository.save('box-breathing');
    await repository.save('988-lifeline');
    await tester.pumpAndSettle();
    expect(find.byType(ResourceCard), findsNWidgets(2));

    await _tapVisible(tester, find.text('Clear saved'));
    expect(find.text('Clear saved resources?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repository.saved, hasLength(2));

    await _tapVisible(tester, find.text('Clear saved'));
    await tester.tap(find.widgetWithText(FilledButton, 'Clear'));
    await tester.pumpAndSettle();
    expect(repository.saved, isEmpty);
    expect(find.textContaining('No saved resources yet'), findsOneWidget);
  });

  testWidgets('tapping a card opens steps, source and actions', (tester) async {
    _setSize(tester, const Size(400, 1400));
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Box breathing'));
    await tester.pumpAndSettle();
    expect(find.text('Breathe in for 4.'), findsOneWidget);
    expect(find.text('Open source'), findsOneWidget);

    await tester.tap(find.widgetWithText(OutlinedButton, 'Save'));
    await tester.pumpAndSettle();
    expect(repository.saved, {'box-breathing'});
    expect(find.text('Breathe in for 4.'), findsNothing);
  });

  testWidgets('the crisis card opens crisis support', (tester) async {
    _setSize(tester, const Size(400, 1400));
    await tester.pumpWidget(_app(repository));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.byType(CrisisSupportScreen), findsOneWidget);
  });

  testWidgets('fits a small phone at 2x text', (tester) async {
    _setSize(tester, const Size(320, 640));
    await tester.pumpWidget(_app(repository, textScale: 2));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Box breathing'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
