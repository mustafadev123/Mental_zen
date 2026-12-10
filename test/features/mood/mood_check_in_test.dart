import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/providers/core_providers.dart';
import 'package:mental_zen/core/providers/repository_providers.dart';
import 'package:mental_zen/core/routing/app_routes.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/models/mood_scale.dart';
import 'package:mental_zen/domain/repositories/save_outcome.dart';
import 'package:mental_zen/features/auth/application/auth_providers.dart';
import 'package:mental_zen/features/mood/presentation/mood_check_in_sheet.dart';
import 'package:mental_zen/features/mood/presentation/mood_style.dart';
import 'package:mental_zen/features/resources/presentation/crisis_support_card.dart';
import 'package:mental_zen/features/today/presentation/today_screen.dart';

import '../../support/fakes.dart';

const _today = '2026-12-09';

Future<void> _pumpToday(
  WidgetTester tester,
  InMemoryMoodRepository moods, {
  bool reduceMotion = false,
  Size size = const Size(800, 1600),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authStateProvider.overrideWith((ref) => Stream<User?>.value(null)),
        clockProvider.overrideWithValue(FixedClock(DateTime(2026, 12, 9, 21))),
        moodRepositoryProvider.overrideWithValue(moods),
        journalRepositoryProvider.overrideWithValue(
          InMemoryJournalRepository(),
        ),
        timezoneSourceProvider.overrideWithValue(const FixedTimezone()),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        onGenerateRoute: AppRoutes.onGenerateRoute,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: const Scaffold(body: TodayScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

MoodOptionTile _tile(WidgetTester tester, int score) => tester.widget(
  find.descendant(
    of: find.byType(MoodCheckInSheet),
    matching: find.byWidgetPredicate(
      (w) => w is MoodOptionTile && w.score == score,
    ),
  ),
);

Finder _sheetMood(int score) => find.descendant(
  of: find.byType(MoodCheckInSheet),
  matching: find.byKey(ValueKey('mood-$score')),
);

Finder get _saveButton => find.widgetWithText(FilledButton, 'Save check-in');

void main() {
  group('MoodScale', () {
    test('every level has a label and spoken text', () {
      for (final score in MoodScale.scores) {
        expect(MoodScale.label(score), isNot('Unknown'));
        expect(MoodScale.semantics(score), contains('$score of 5'));
      }
      expect(MoodScale.isValid(0), isFalse);
      expect(MoodScale.isValid(6), isFalse);
    });
  });

  group('mood check-in sheet', () {
    testWidgets('tapping a mood on Today opens the sheet with it selected', (
      tester,
    ) async {
      final moods = InMemoryMoodRepository();
      await _pumpToday(tester, moods);
      expect(find.text('Check in to start your streak'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Good, mood 4 of 5'));
      await tester.pumpAndSettle();

      expect(find.byType(MoodCheckInSheet), findsOneWidget);
      expect(_tile(tester, 4).selected, isTrue);
      expect(_tile(tester, 2).selected, isFalse);

      await tester.tap(_saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Checked in for today'), findsOneWidget);
      final saved = moods.days[_today]!;
      expect(saved.score, 4);
      expect(saved.timezone, 'America/New_York');

      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(MoodCheckInSheet), findsNothing);
      expect(find.text('Feeling good'), findsOneWidget);
      expect(find.text('Edit check-in'), findsOneWidget);
    });

    testWidgets('Save is disabled until a mood is chosen', (tester) async {
      await _pumpToday(tester, InMemoryMoodRepository());
      final context = tester.element(find.byType(TodayScreen));
      showMoodCheckInSheet(context);
      await tester.pumpAndSettle();

      expect(tester.widget<FilledButton>(_saveButton).onPressed, isNull);
      expect(find.text('Choose a mood to save.'), findsOneWidget);

      await tester.tap(_sheetMood(2));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(_saveButton).onPressed, isNotNull);
    });

    testWidgets('offline save says it will sync', (tester) async {
      final moods = InMemoryMoodRepository()..outcome = SaveOutcome.pendingSync;
      await _pumpToday(tester, moods);
      await tester.tap(find.bySemanticsLabel('Okay, mood 3 of 5'));
      await tester.pumpAndSettle();
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Saved offline · will sync'), findsOneWidget);
    });

    testWidgets('a failed save keeps the selection and offers Retry', (
      tester,
    ) async {
      final moods = InMemoryMoodRepository()..failNext = true;
      await _pumpToday(tester, moods);
      await tester.tap(find.bySemanticsLabel('Great, mood 5 of 5'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'sleep'));
      await tester.pump();
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();

      expect(find.textContaining('Your selection is kept'), findsOneWidget);
      expect(_tile(tester, 5).selected, isTrue);
      expect(moods.days, isEmpty);

      await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(moods.days[_today]!.score, 5);
      expect(moods.days[_today]!.tags, ['sleep']);
    });

    testWidgets('re-opening the same day edits the existing check-in', (
      tester,
    ) async {
      final moods = InMemoryMoodRepository();
      moods.days[_today] = MoodCheckIn(
        score: 2,
        localDate: _today,
        utcTimestamp: DateTime.utc(2026, 12, 9, 14),
        timezone: 'America/New_York',
        tags: const ['exams'],
        note: 'Long day.',
      );
      await _pumpToday(tester, moods);
      expect(find.text('Feeling low'), findsOneWidget);

      await tester.tap(find.text('Edit check-in'));
      await tester.pumpAndSettle();
      expect(find.text('Update today\'s check-in'), findsOneWidget);
      expect(_tile(tester, 2).selected, isTrue);
      expect(find.text('Long day.'), findsOneWidget);

      await tester.tap(_sheetMood(4));
      await tester.pumpAndSettle();
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();

      expect(find.text('Check-in updated'), findsOneWidget);
      expect(moods.days, hasLength(1));
      final saved = moods.days[_today]!;
      expect(saved.score, 4);
      expect(saved.tags, ['exams']);
      expect(saved.note, 'Long day.');
    });

    testWidgets('tags: custom tags are normalized and capped at five', (
      tester,
    ) async {
      final moods = InMemoryMoodRepository();
      await _pumpToday(tester, moods);
      await tester.tap(find.bySemanticsLabel('Okay, mood 3 of 5'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextField, 'Add your own tag'),
        '  Gym  ',
      );
      await tester.tap(find.byTooltip('Add tag'));
      await tester.pump();
      expect(find.widgetWithText(FilterChip, 'gym'), findsOneWidget);

      for (final tag in ['sleep', 'studies', 'exams', 'work']) {
        await tester.tap(find.widgetWithText(FilterChip, tag));
        await tester.pump();
      }
      await tester.tap(find.widgetWithText(FilterChip, 'family'));
      await tester.pump();
      expect(find.text('Choose no more than five tags.'), findsOneWidget);

      await tester.tap(_saveButton);
      await tester.pumpAndSettle();
      expect(moods.days[_today]!.tags, [
        'gym',
        'sleep',
        'studies',
        'exams',
        'work',
      ]);
    });

    testWidgets('completion animation runs, and is skipped with reduced '
        'motion', (tester) async {
      await _pumpToday(tester, InMemoryMoodRepository());
      await tester.tap(find.bySemanticsLabel('Good, mood 4 of 5'));
      await tester.pumpAndSettle();
      await tester.tap(_saveButton);
      await tester.pump();
      await tester.pump();

      Animation<double> mark() => tester
          .widget<CheckInCompleteMark>(find.byType(CheckInCompleteMark))
          .animation;
      expect(mark().value, lessThan(1));
      await tester.pumpAndSettle();
      expect(mark().value, 1);
    });

    testWidgets('reduced motion shows the finished mark at once', (
      tester,
    ) async {
      await _pumpToday(tester, InMemoryMoodRepository(), reduceMotion: true);
      await tester.tap(find.bySemanticsLabel('Good, mood 4 of 5'));
      await tester.pumpAndSettle();
      await tester.tap(_saveButton);
      await tester.pump();
      await tester.pump();

      final mark = tester.widget<CheckInCompleteMark>(
        find.byType(CheckInCompleteMark),
      );
      expect(mark.animation.value, 1);
    });

    testWidgets('fits a small phone at 2x text size', (tester) async {
      await _pumpToday(
        tester,
        InMemoryMoodRepository(),
        size: const Size(320, 640),
        textScale: 2,
      );
      await tester.ensureVisible(find.bySemanticsLabel('Low, mood 2 of 5'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Low, mood 2 of 5'));
      await tester.pumpAndSettle();
      expect(find.byType(MoodCheckInSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a note with a crisis phrase shows crisis support', (
      tester,
    ) async {
      await _pumpToday(tester, InMemoryMoodRepository());
      await tester.tap(find.bySemanticsLabel('Very low, mood 1 of 5'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Short note (optional, private)'),
        'I want to hurt myself',
      );
      await tester.tap(_saveButton);
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byType(MoodCheckInSheet),
          matching: find.byType(CrisisSupportCard),
        ),
        findsOneWidget,
      );
    });
  });
}
