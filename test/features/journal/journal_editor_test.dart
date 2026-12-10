import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/providers/core_providers.dart';
import 'package:mental_zen/core/providers/repository_providers.dart';
import 'package:mental_zen/core/routing/app_routes.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/domain/models/journal_entry.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/repositories/save_outcome.dart';
import 'package:mental_zen/domain/services/recovered_draft.dart';
import 'package:mental_zen/features/auth/application/auth_providers.dart';
import 'package:mental_zen/features/journal/presentation/journal_list_screen.dart';

import '../../support/fakes.dart';

const _today = '2026-12-09';

Future<void> _pumpJournal(
  WidgetTester tester, {
  InMemoryJournalRepository? journal,
  InMemoryMoodRepository? moods,
  Size size = const Size(800, 1400),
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
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: const Scaffold(body: JournalListScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _openNewEntry(WidgetTester tester) async {
  await tester.tap(find.text('New entry'));
  await tester.pumpAndSettle();
}

Future<void> _settleAutosave(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

Finder get _editorField => find.byType(TextField).first;

MoodCheckIn _checkIn(String day, int score) => MoodCheckIn(
  score: score,
  localDate: day,
  utcTimestamp: DateTime.utc(2026, 12, 9),
  timezone: 'America/New_York',
);

void main() {
  group('RecoveredDraft', () {
    test('marks the copy and keeps the text, tags and day', () {
      const draft = JournalDraft(
        body: 'My text',
        localDate: '2026-12-08',
        tags: ['exams'],
      );
      final copy = RecoveredDraft.from(draft, DateTime(2026, 12, 9, 21, 5));
      expect(copy.body, startsWith('Recovered draft · Dec 9, 9:05 PM'));
      expect(copy.body, endsWith('My text'));
      expect(copy.tags, ['exams']);
      expect(copy.localDate, '2026-12-08');
    });
  });

  group('journal editor', () {
    testWidgets('autosaves 5 seconds after the first change', (tester) async {
      final journal = InMemoryJournalRepository();
      await _pumpJournal(tester, journal: journal);
      await _openNewEntry(tester);

      await tester.enterText(_editorField, 'A calm evening.');
      await tester.pump(const Duration(seconds: 4));
      expect(journal.creates, 0);
      expect(find.text('Unsaved'), findsOneWidget);

      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      expect(journal.creates, 1);
      expect(find.text('Saved'), findsOneWidget);
      expect(journal.entries.values.single.body, 'A calm evening.');
      expect(journal.entries.values.single.localDate, _today);
    });

    testWidgets('keeps saving while the user types without pausing', (
      tester,
    ) async {
      final journal = InMemoryJournalRepository();
      await _pumpJournal(tester, journal: journal);
      await _openNewEntry(tester);

      await tester.enterText(_editorField, 'One');
      await tester.pump(const Duration(seconds: 3));
      await tester.enterText(_editorField, 'One two');
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(journal.creates, 1);
      expect(journal.entries.values.single.body, 'One two');
    });

    testWidgets('offline saves report "Saved offline"', (tester) async {
      final journal = InMemoryJournalRepository()
        ..outcome = SaveOutcome.pendingSync;
      await _pumpJournal(tester, journal: journal);
      await _openNewEntry(tester);

      await tester.enterText(_editorField, 'Written on a train.');
      await _settleAutosave(tester);

      expect(find.text('Saved offline'), findsOneWidget);
    });

    testWidgets('a failed save keeps the text and offers Retry', (
      tester,
    ) async {
      final journal = InMemoryJournalRepository()..failNext = true;
      await _pumpJournal(tester, journal: journal);
      await _openNewEntry(tester);

      await tester.enterText(_editorField, 'Do not lose this.');
      await _settleAutosave(tester);

      expect(find.text('Save failed'), findsOneWidget);
      expect(find.text('Do not lose this.'), findsOneWidget);
      expect(find.text('Couldn\'t save. Your text is kept.'), findsOneWidget);

      await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
      await tester.pumpAndSettle();
      expect(find.text('Saved'), findsOneWidget);
      expect(journal.entries.values.single.body, 'Do not lose this.');
    });

    testWidgets('leaving right after typing saves once, not twice', (
      tester,
    ) async {
      final journal = InMemoryJournalRepository();
      await _pumpJournal(tester, journal: journal);
      await _openNewEntry(tester);

      await tester.enterText(_editorField, 'Quick note.');
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 6));

      expect(journal.creates, 1);
      expect(journal.entries, hasLength(1));
      expect(find.text('Quick note.'), findsOneWidget, reason: 'list preview');
    });

    testWidgets('going to the background flushes the draft', (tester) async {
      final journal = InMemoryJournalRepository();
      await _pumpJournal(tester, journal: journal);
      await _openNewEntry(tester);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);

      await tester.enterText(_editorField, 'Before the phone locks.');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump();
      await tester.pump();

      expect(journal.creates, 1);
      expect(journal.entries.values.single.body, 'Before the phone locks.');

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
    });

    testWidgets('a pre-filled prompt alone is never saved', (tester) async {
      final journal = InMemoryJournalRepository();
      await _pumpJournal(tester, journal: journal);
      final context = tester.element(find.byType(JournalListScreen));
      Navigator.of(context).pushNamed(
        AppRoutes.journalEditor,
        arguments: const JournalEditorArgs(
          prefilledPrompt: 'What helped today?',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('What helped today?'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.pump(const Duration(seconds: 6));
      expect(journal.creates, 0);
    });

    testWidgets('editing an entry saves the next version', (tester) async {
      final journal = InMemoryJournalRepository();
      await journal.create(
        'e1',
        const JournalDraft(body: 'First draft', localDate: '2026-12-08'),
      );
      await _pumpJournal(tester, journal: journal);

      await tester.tap(find.text('First draft'));
      await tester.pumpAndSettle();
      await tester.enterText(_editorField, 'Second draft');
      await _settleAutosave(tester);

      final saved = journal.entries['e1']!;
      expect(saved.version, 2);
      expect(saved.body, 'Second draft');
      expect(saved.localDate, '2026-12-08', reason: 'keeps its original day');
    });

    testWidgets('tags chosen in the editor are saved with the entry', (
      tester,
    ) async {
      final journal = InMemoryJournalRepository();
      await _pumpJournal(tester, journal: journal, size: const Size(400, 900));
      await _openNewEntry(tester);
      await tester.enterText(_editorField, 'Long study session.');

      await tester.tap(find.text('Add tags'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'studies'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Done'));
      await tester.pumpAndSettle();
      await _settleAutosave(tester);

      expect(journal.entries.values.single.tags, ['studies']);
    });

    testWidgets('in landscape, tags sit in a side panel beside the text', (
      tester,
    ) async {
      final journal = InMemoryJournalRepository();
      await _pumpJournal(tester, journal: journal, size: const Size(900, 420));
      await _openNewEntry(tester);

      expect(find.text('Add tags'), findsNothing);
      expect(find.text('Tags'), findsOneWidget);
      await tester.enterText(_editorField, 'Sideways.');
      await tester.tap(find.widgetWithText(FilterChip, 'sleep'));
      await tester.pump();
      await _settleAutosave(tester);

      expect(journal.entries.values.single.tags, ['sleep']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a new entry links to the day\'s check-in', (tester) async {
      final journal = InMemoryJournalRepository();
      final moods = InMemoryMoodRepository()
        ..days[_today] = _checkIn(_today, 4);
      await _pumpJournal(tester, journal: journal, moods: moods);
      await _openNewEntry(tester);

      expect(find.bySemanticsLabel('Mood: Good'), findsOneWidget);
      await tester.enterText(_editorField, 'Good day.');
      await _settleAutosave(tester);

      expect(journal.entries.values.single.moodRef, _today);
    });

    testWidgets('Delete in the menu removes the entry after confirming', (
      tester,
    ) async {
      final journal = InMemoryJournalRepository();
      await journal.create(
        'e1',
        const JournalDraft(body: 'Old thoughts', localDate: _today),
      );
      await _pumpJournal(tester, journal: journal);
      await tester.tap(find.text('Old thoughts'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('More options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete entry'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this entry?'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(journal.entries, isEmpty);
      expect(find.text('Write your first entry.'), findsOneWidget);
    });
  });

  group('conflicts', () {
    Future<InMemoryJournalRepository> openEntry(WidgetTester tester) async {
      final journal = InMemoryJournalRepository();
      await journal.create(
        'e1',
        const JournalDraft(body: 'Original', localDate: _today),
      );
      await _pumpJournal(tester, journal: journal);
      await tester.tap(find.text('Original'));
      await tester.pumpAndSettle();
      return journal;
    }

    testWidgets('keeps the newest version plus a recovered-draft copy', (
      tester,
    ) async {
      final journal = await openEntry(tester);
      await tester.enterText(_editorField, 'Written on my phone');
      journal.remoteEdit('e1', 'Written on my laptop');
      await _settleAutosave(tester);

      expect(journal.entries, hasLength(2));
      expect(journal.entries['e1']!.body, 'Written on my laptop');
      final copy = journal.entries.values.firstWhere((e) => e.id != 'e1');
      expect(copy.body, startsWith(RecoveredDraft.marker));
      expect(copy.body, endsWith('Written on my phone'));

      expect(find.text('Written on my laptop'), findsOneWidget);
      expect(find.textContaining('changed on another device'), findsOneWidget);

      await tester.tap(find.text('Open recovered draft'));
      await tester.pumpAndSettle();
      expect(find.text(copy.body!), findsOneWidget);
    });

    testWidgets('an entry deleted elsewhere continues as a recovered draft', (
      tester,
    ) async {
      final journal = await openEntry(tester);
      await tester.enterText(_editorField, 'Still writing');
      journal.remoteEdit('e1', null);
      await _settleAutosave(tester);

      final copy = journal.entries.values.single;
      expect(copy.body, endsWith('Still writing'));
      expect(find.textContaining('deleted on another device'), findsOneWidget);

      await tester.enterText(_editorField, '${copy.body} and more');
      await _settleAutosave(tester);
      expect(journal.entries[copy.id]!.version, 2);
    });

    testWidgets('a newer version with no local edits simply replaces the '
        'text', (tester) async {
      final journal = await openEntry(tester);
      journal.remoteEdit('e1', 'Fixed a typo on the laptop');
      await tester.pumpAndSettle();

      expect(find.text('Fixed a typo on the laptop'), findsOneWidget);
      expect(journal.entries, hasLength(1));
      expect(find.textContaining('another device'), findsNothing);
    });
  });

  group('journal list', () {
    Future<InMemoryJournalRepository> seeded() async {
      final journal = InMemoryJournalRepository();
      await journal.create(
        'a',
        const JournalDraft(
          body: 'Exam prep all evening',
          localDate: _today,
          tags: ['exams', 'studies'],
        ),
      );
      await journal.create(
        'b',
        const JournalDraft(
          body: 'Walked with friends',
          localDate: '2026-12-08',
          tags: ['friends'],
        ),
      );
      await journal.create(
        'c',
        const JournalDraft(body: 'Slept badly', localDate: '2026-12-08'),
      );
      await journal.create(
        'd',
        const JournalDraft(body: 'Older note', localDate: '2026-11-30'),
      );
      return journal;
    }

    testWidgets('groups entries by day with that day\'s mood dot', (
      tester,
    ) async {
      final moods = InMemoryMoodRepository()
        ..days['2026-12-08'] = _checkIn('2026-12-08', 2);
      await _pumpJournal(tester, journal: await seeded(), moods: moods);

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Yesterday'), findsOneWidget);
      expect(find.text('Monday, November 30'), findsOneWidget);
      expect(find.bySemanticsLabel('Yesterday. Mood: Low'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Walked with friends')).dy,
        greaterThan(tester.getTopLeft(find.text('Yesterday')).dy),
      );
    });

    testWidgets('search by tag filters the list', (tester) async {
      await _pumpJournal(tester, journal: await seeded());

      await tester.enterText(
        find.widgetWithText(TextField, 'Search by tag'),
        'ex',
      );
      await tester.pumpAndSettle();
      expect(find.text('Exam prep all evening'), findsOneWidget);
      expect(find.text('Walked with friends'), findsNothing);

      await tester.tap(find.widgetWithText(ChoiceChip, 'friends'));
      await tester.pumpAndSettle();
      expect(find.text('Walked with friends'), findsOneWidget);
      expect(find.text('Exam prep all evening'), findsNothing);

      await tester.enterText(
        find.widgetWithText(TextField, 'Search by tag'),
        'zzz',
      );
      await tester.pumpAndSettle();
      expect(find.text('No entries tagged "zzz"'), findsOneWidget);
      await tester.tap(find.text('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('Older note'), findsOneWidget);
    });

    testWidgets('swipe to delete asks first', (tester) async {
      final journal = await seeded();
      await _pumpJournal(tester, journal: journal);

      await tester.drag(find.text('Slept badly'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Slept badly'), findsOneWidget);
      expect(journal.deletes, 0);

      await tester.drag(find.text('Slept badly'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Slept badly'), findsNothing);
      expect(journal.entries.containsKey('c'), isFalse);
    });

    testWidgets('a failed delete brings the entry back', (tester) async {
      final journal = await seeded()
        ..failNextDelete = true;
      await _pumpJournal(tester, journal: journal);

      await tester.drag(find.text('Slept badly'), const Offset(-600, 0));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Slept badly'), findsOneWidget);
      expect(
        find.text('Couldn\'t delete the entry. Try again.'),
        findsOneWidget,
      );
    });

    testWidgets('the menu button also deletes', (tester) async {
      final journal = await seeded();
      await _pumpJournal(tester, journal: journal);

      await tester.tap(find.byTooltip('Entry options').at(2));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(journal.entries.containsKey('c'), isFalse);
    });

    testWidgets('long press edits tags and saves the next version', (
      tester,
    ) async {
      final journal = await seeded();
      await _pumpJournal(tester, journal: journal);

      await tester.longPress(find.text('Slept badly'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilterChip, 'sleep'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save tags'));
      await tester.pumpAndSettle();

      expect(journal.entries['c']!.tags, ['sleep']);
      expect(journal.entries['c']!.version, 2);
      expect(journal.entries['c']!.body, 'Slept badly');
      expect(find.text('#sleep'), findsOneWidget);
    });

    testWidgets('list and editor fit a small phone at 2x text size', (
      tester,
    ) async {
      final journal = await seeded();
      await journal.create(
        'r',
        RecoveredDraft.from(
          const JournalDraft(body: 'Lost', localDate: _today, tags: ['exams']),
          DateTime(2026, 12, 9, 20),
        ),
      );
      await _pumpJournal(
        tester,
        journal: journal,
        size: const Size(320, 640),
        textScale: 2,
      );
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('New entry'));
      await tester.pumpAndSettle();
      await tester.enterText(_editorField, 'Small screen');
      await tester.pump();
      expect(tester.takeException(), isNull);
      await _settleAutosave(tester);
    });

    testWidgets('recovered drafts are labelled', (tester) async {
      final journal = InMemoryJournalRepository();
      await journal.create(
        'r',
        RecoveredDraft.from(
          const JournalDraft(body: 'Lost words', localDate: _today),
          DateTime(2026, 12, 9, 20),
        ),
      );
      await _pumpJournal(tester, journal: journal);

      expect(find.text('Recovered draft'), findsOneWidget);
      expect(find.text('Lost words'), findsOneWidget);
    });
  });
}
