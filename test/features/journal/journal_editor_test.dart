import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/providers/core_providers.dart';
import 'package:mental_zen/core/providers/repository_providers.dart';
import 'package:mental_zen/core/routing/app_routes.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/domain/models/journal_entry.dart';
import 'package:mental_zen/domain/repositories/save_outcome.dart';
import 'package:mental_zen/features/auth/application/auth_providers.dart';
import 'package:mental_zen/features/journal/presentation/journal_list_screen.dart';
import 'package:mental_zen/features/today/presentation/today_screen.dart';

import '../../support/fakes.dart';

Widget _app({
  required Widget home,
  InMemoryJournalRepository? journal,
  InMemoryMoodRepository? moods,
}) {
  return ProviderScope(
    overrides: [
      authStateProvider.overrideWith((ref) => Stream<User?>.value(null)),
      clockProvider.overrideWithValue(FixedClock(DateTime(2026, 12, 9, 21))),
      journalRepositoryProvider.overrideWithValue(
        journal ?? InMemoryJournalRepository(),
      ),
      moodRepositoryProvider.overrideWithValue(
        moods ?? InMemoryMoodRepository(),
      ),
      timezoneSourceProvider.overrideWithValue(const FixedTimezone()),
    ],
    child: MaterialApp(
      theme: AppTheme.dark,
      onGenerateRoute: AppRoutes.onGenerateRoute,
      home: Scaffold(body: home),
    ),
  );
}

Future<void> _openNewEntry(WidgetTester tester) async {
  await tester.tap(find.text('New entry'));
  await tester.pumpAndSettle();
}

void main() {
  group('journal editor', () {
    testWidgets('autosaves 5 seconds after typing stops', (tester) async {
      final journal = InMemoryJournalRepository();
      await tester.pumpWidget(
        _app(home: const JournalListScreen(), journal: journal),
      );
      await tester.pumpAndSettle();
      await _openNewEntry(tester);

      await tester.enterText(find.byType(TextField), 'A calm evening.');
      await tester.pump(const Duration(seconds: 4));
      expect(journal.creates, 0);
      expect(find.text('Unsaved'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(journal.creates, 1);
      expect(find.text('Saved'), findsOneWidget);
      expect(journal.entries.values.single.body, 'A calm evening.');
      expect(journal.entries.values.single.localDate, '2026-12-09');
    });

    testWidgets('offline saves report "Saved offline"', (tester) async {
      final journal = InMemoryJournalRepository()
        ..outcome = SaveOutcome.pendingSync;
      await tester.pumpWidget(
        _app(home: const JournalListScreen(), journal: journal),
      );
      await tester.pumpAndSettle();
      await _openNewEntry(tester);

      await tester.enterText(find.byType(TextField), 'Written on a train.');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(find.text('Saved offline'), findsOneWidget);
    });

    testWidgets('a failed save keeps the text and offers Retry', (
      tester,
    ) async {
      final journal = InMemoryJournalRepository()..failNext = true;
      await tester.pumpWidget(
        _app(home: const JournalListScreen(), journal: journal),
      );
      await tester.pumpAndSettle();
      await _openNewEntry(tester);

      await tester.enterText(find.byType(TextField), 'Do not lose this.');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      expect(find.text('Save failed'), findsOneWidget);
      expect(find.text('Do not lose this.'), findsOneWidget);

      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsOneWidget);
      expect(journal.entries.values.single.body, 'Do not lose this.');
    });

    testWidgets('leaving right after typing saves once, not twice', (
      tester,
    ) async {
      final journal = InMemoryJournalRepository();
      await tester.pumpWidget(
        _app(home: const JournalListScreen(), journal: journal),
      );
      await tester.pumpAndSettle();
      await _openNewEntry(tester);

      await tester.enterText(find.byType(TextField), 'Quick note.');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 6));

      expect(journal.creates, 1);
      expect(journal.entries, hasLength(1));
      expect(find.text('Quick note.'), findsOneWidget, reason: 'list preview');
    });

    testWidgets('editing an entry saves the next version', (tester) async {
      final journal = InMemoryJournalRepository();
      await journal.create(
        'e1',
        const JournalDraft(body: 'First draft', localDate: '2026-12-08'),
      );
      await tester.pumpWidget(
        _app(home: const JournalListScreen(), journal: journal),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('First draft'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Second draft');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();

      final saved = journal.entries['e1']!;
      expect(saved.version, 2);
      expect(saved.body, 'Second draft');
      expect(saved.localDate, '2026-12-08', reason: 'keeps its original day');
    });
  });

  group('today check-in', () {
    testWidgets('offline check-in says it will sync', (tester) async {
      final moods = InMemoryMoodRepository()..outcome = SaveOutcome.pendingSync;
      await tester.pumpWidget(_app(home: const TodayScreen(), moods: moods));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save check-in'));
      await tester.pumpAndSettle();

      expect(find.text('Saved offline · will sync'), findsOneWidget);
      final saved = moods.days['2026-12-09']!;
      expect(saved.timezone, 'America/New_York');
    });

    testWidgets('a failed check-in keeps the selection and offers Retry', (
      tester,
    ) async {
      final moods = InMemoryMoodRepository()..failNext = true;
      await tester.pumpWidget(_app(home: const TodayScreen(), moods: moods));
      await tester.pumpAndSettle();

      await tester.tap(find.text('5'));
      await tester.pump();
      await tester.tap(find.text('Save check-in'));
      await tester.pumpAndSettle();

      expect(find.textContaining('Your selection is kept'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await tester.pumpAndSettle();
      expect(moods.days['2026-12-09']!.score, 5);
    });
  });
}
