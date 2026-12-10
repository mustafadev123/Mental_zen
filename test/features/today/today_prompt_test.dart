import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/providers/core_providers.dart';
import 'package:mental_zen/core/providers/repository_providers.dart';
import 'package:mental_zen/core/routing/app_routes.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/models/reflective_prompt.dart';
import 'package:mental_zen/domain/models/user_profile.dart';
import 'package:mental_zen/domain/services/baseline_prompts.dart';
import 'package:mental_zen/domain/services/mood_validator.dart';
import 'package:mental_zen/features/auth/application/auth_providers.dart';
import 'package:mental_zen/features/today/presentation/today_screen.dart';

import '../../support/fakes.dart';

final _now = DateTime(2026, 12, 9, 21);

class _World {
  final moods = InMemoryMoodRepository();
  final journal = InMemoryJournalRepository();
  final insights = InMemoryInsightRepository();
  final profiles = InMemoryProfileRepository(
    const UserProfile(
      uid: 'alice',
      timezone: 'America/New_York',
      aiConsent: AiConsent(),
    ),
  );

  void add(
    int daysAgo,
    int score, {
    List<String> tags = const [],
    String? note,
  }) {
    final date = DateTime(_now.year, _now.month, _now.day - daysAgo);
    final id = MoodValidator.dateId(date);
    moods.days[id] = MoodCheckIn(
      score: score,
      localDate: id,
      utcTimestamp: date.toUtc(),
      timezone: 'America/New_York',
      tags: tags,
      note: note,
    );
  }

  /// Section 9 "normal" case: exams (4 of 5 low) beats friends (3 of 4 high).
  void addNormalTwoWeeks() {
    const scores = [2, 4, 1, 5, 3, 2, 4, 1, 4, 2, 5, 2, 3, 3];
    const tags = <List<String>>[
      ['exams'], ['friends'], ['exams'], ['friends'], [], ['exams'], [], //
      [], ['friends'], ['exams'], [], [], ['friends'], ['exams'],
    ];
    for (var i = 0; i < scores.length; i++) {
      add(scores.length - 1 - i, scores[i], tags: tags[i]);
    }
  }
}

Future<void> _pump(
  WidgetTester tester,
  _World world, {
  Size size = const Size(800, 2400),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authStateProvider.overrideWith((ref) => Stream<User?>.value(null)),
        currentUidProvider.overrideWithValue('alice'),
        clockProvider.overrideWithValue(FixedClock(_now)),
        moodRepositoryProvider.overrideWithValue(world.moods),
        journalRepositoryProvider.overrideWithValue(world.journal),
        insightRepositoryProvider.overrideWithValue(world.insights),
        profileRepositoryProvider.overrideWithValue(world.profiles),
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
        home: const Scaffold(body: TodayScreen()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

const _examsQuestion = 'Days tagged "exams" were more often low days';

void main() {
  testWidgets('sparse data: a labelled general prompt with progress', (
    tester,
  ) async {
    final world = _World()
      ..add(1, 3)
      ..add(2, 4)
      ..add(3, 2);
    await _pump(tester, world);

    expect(find.text('General prompt'), findsOneWidget);
    expect(find.text('3 of 7 check-ins'), findsOneWidget);
    expect(find.text(BaselinePrompts.questionFor(_now)), findsOneWidget);
    expect(find.textContaining('confidence'), findsNothing);
  });

  testWidgets('a pattern prompt shows its basis, confidence and "Why?"', (
    tester,
  ) async {
    final world = _World()..addNormalTwoWeeks();
    await _pump(tester, world);

    expect(find.text('Reflective prompt'), findsOneWidget);
    expect(find.text('High confidence'), findsOneWidget);
    expect(find.textContaining(_examsQuestion), findsOneWidget);
    expect(
      find.text('Low mood on 4 of 5 days tagged exams, vs. 6 of 14 overall.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Why?'));
    await tester.pumpAndSettle();
    expect(find.text('Why am I seeing this?'), findsOneWidget);
    expect(find.textContaining('High: seen on 5 or more days'), findsOneWidget);
    expect(find.textContaining('never reads your journal'), findsOneWidget);
    expect(find.text('Not a diagnosis'), findsOneWidget);
  });

  testWidgets('"Another prompt" moves to the next candidate', (tester) async {
    final world = _World()..addNormalTwoWeeks();
    await _pump(tester, world);

    await tester.tap(find.text('Another prompt'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Days tagged "friends"'), findsOneWidget);
    expect(find.text('Medium confidence'), findsOneWidget);

    await tester.tap(find.text('Another prompt'));
    await tester.pumpAndSettle();
    expect(find.text('General prompt'), findsOneWidget);
    expect(world.insights.recorded, isEmpty, reason: 'nothing written');
  });

  testWidgets('"Write about it" only pre-fills the editor', (tester) async {
    final world = _World()..addNormalTwoWeeks();
    await _pump(tester, world);

    await tester.tap(find.text('Write about it'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Prompt: $_examsQuestion'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.pump(const Duration(seconds: 6));
    expect(world.journal.creates, 0);
  });

  testWidgets('feedback is recorded and shown, with no other writes', (
    tester,
  ) async {
    final world = _World()..addNormalTwoWeeks();
    await _pump(tester, world);

    await tester.tap(find.byTooltip('Helpful'));
    await tester.pumpAndSettle();

    expect(find.text('Thanks for the feedback.'), findsOneWidget);
    expect(world.insights.recorded.single.tag, 'exams');
    expect(
      world.insights.feedback['2026-12-09']!['low_tag-exams'],
      PromptFeedback.helpful,
    );
    final button = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.thumb_up_rounded),
    );
    expect(button.isSelected, isTrue);
    expect(world.moods.saves, 0);
    expect(world.journal.creates, 0);
  });

  testWidgets('failed feedback says so', (tester) async {
    final world = _World()..addNormalTwoWeeks();
    world.insights.failNext = true;
    await _pump(tester, world);

    await tester.tap(find.byTooltip('Not helpful'));
    await tester.pumpAndSettle();
    expect(
      find.text('Couldn\'t save your feedback. Try again.'),
      findsOneWidget,
    );
  });

  testWidgets('prompts can be turned off and back on', (tester) async {
    final world = _World()..addNormalTwoWeeks();
    await _pump(tester, world);

    await tester.tap(find.text('Why?'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Turn off reflective prompts'));
    await tester.tap(find.text('Turn off reflective prompts'));
    await tester.pumpAndSettle();

    expect(world.profiles.profile!.aiConsent.prompts, isFalse);
    expect(find.text('Reflective prompts are off'), findsOneWidget);
    expect(find.textContaining(_examsQuestion), findsNothing);

    await tester.tap(find.text('Turn on'));
    await tester.pumpAndSettle();
    expect(world.profiles.profile!.aiConsent.prompts, isTrue);
    expect(find.textContaining(_examsQuestion), findsOneWidget);
  });

  testWidgets('a crisis phrase in today\'s note pauses the prompt', (
    tester,
  ) async {
    final world = _World()..addNormalTwoWeeks();
    world.add(0, 1, note: 'I keep thinking about suicide');
    await _pump(tester, world);

    expect(find.text('Today\'s prompt is paused'), findsOneWidget);
    expect(find.text('See support options'), findsOneWidget);
    expect(find.text('Was this helpful?'), findsNothing);
    expect(find.textContaining(_examsQuestion), findsNothing);
  });

  testWidgets('checking in updates the prompt and streak right away', (
    tester,
  ) async {
    final world = _World();
    for (var d = 1; d <= 6; d++) {
      world.add(d, 3);
    }
    await _pump(tester, world);
    expect(find.text('6 of 7 check-ins'), findsOneWidget);
    expect(find.text('6-day check-in streak'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('Okay, mood 3 of 5'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Save check-in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(find.text('General prompt'), findsNothing);
    expect(find.textContaining('fairly steady'), findsOneWidget);
    expect(find.text('7-day check-in streak'), findsOneWidget);
  });

  testWidgets('fits a small phone at 2x text size', (tester) async {
    final world = _World()..addNormalTwoWeeks();
    await _pump(tester, world, size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('Why?'), 200);
    await tester.tap(find.text('Why?'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
