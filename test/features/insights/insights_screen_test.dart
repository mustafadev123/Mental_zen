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
import 'package:mental_zen/domain/services/mood_validator.dart';
import 'package:mental_zen/features/auth/application/auth_providers.dart';
import 'package:mental_zen/features/insights/presentation/insight_detail_screen.dart';
import 'package:mental_zen/features/insights/presentation/insights_screen.dart';
import 'package:mental_zen/features/insights/presentation/mood_chart.dart';

import '../../support/fakes.dart';

final _now = DateTime(2026, 12, 9, 21);

class _World {
  final moods = InMemoryMoodRepository();
  final insights = InMemoryInsightRepository();

  void add(int daysAgo, int score, [List<String> tags = const []]) {
    final date = DateTime(_now.year, _now.month, _now.day - daysAgo);
    final id = MoodValidator.dateId(date);
    moods.days[id] = MoodCheckIn(
      score: score,
      localDate: id,
      utcTimestamp: date.toUtc(),
      timezone: 'America/New_York',
      tags: tags,
    );
  }

  /// Section 9 "normal" case over the last 14 days.
  void addNormalTwoWeeks() {
    const scores = [2, 4, 1, 5, 3, 2, 4, 1, 4, 2, 5, 2, 3, 3];
    const tags = <List<String>>[
      ['exams'], ['friends'], ['exams'], ['friends'], [], ['exams'], [], //
      [], ['friends'], ['exams'], [], [], ['friends'], ['exams'],
    ];
    for (var i = 0; i < scores.length; i++) {
      add(scores.length - 1 - i, scores[i], tags[i]);
    }
  }
}

Future<void> _pump(
  WidgetTester tester,
  _World world, {
  Widget home = const Scaffold(body: InsightsScreen()),
  Size size = const Size(800, 2000),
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
        journalRepositoryProvider.overrideWithValue(
          InMemoryJournalRepository(),
        ),
        insightRepositoryProvider.overrideWithValue(world.insights),
        profileRepositoryProvider.overrideWithValue(
          InMemoryProfileRepository(),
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
        home: home,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('fewer than 7 check-ins: "Not enough data yet (5 of 7)"', (
    tester,
  ) async {
    final world = _World();
    for (var d = 1; d <= 5; d++) {
      world.add(d, 3);
    }
    await _pump(tester, world);

    expect(find.text('Not enough data yet (5 of 7)'), findsOneWidget);
    expect(find.byType(MoodChart), findsNothing);
    expect(find.text('Check in'), findsOneWidget);
    expect(find.textContaining('Patterns appear after 7'), findsOneWidget);
  });

  testWidgets('a full week shows the chart with sample sizes', (tester) async {
    final world = _World();
    for (var d = 0; d < 7; d++) {
      world.add(d, d.isEven ? 4 : 2, d < 3 ? ['exams'] : const []);
    }
    await _pump(tester, world);

    expect(find.byType(MoodChart), findsOneWidget);
    expect(find.text('Mood this week'), findsOneWidget);
    expect(
      find.text('n = 7 check-ins · Not a diagnosis or medical advice.'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsLabel(RegExp(r'^Mood chart, last 7 days: 7 check-ins')),
      findsOneWidget,
    );
    expect(find.text('Mood by tag'), findsOneWidget);
    expect(find.textContaining('n = 3'), findsOneWidget);
  });

  testWidgets('Month counts 30 days and shows missing days as gaps', (
    tester,
  ) async {
    final world = _World();
    for (final d in [0, 1, 2, 3, 4, 10, 12, 15, 20, 25]) {
      world.add(d, 3, d == 0 ? ['sleep'] : const []);
    }
    await _pump(tester, world);
    expect(find.textContaining('Not enough data yet (5 of 7)'), findsOneWidget);

    await tester.tap(find.text('Month'));
    await tester.pumpAndSettle();
    expect(find.text('Mood over 30 days'), findsOneWidget);
    expect(find.textContaining('10 of 30 days checked in'), findsOneWidget);
    expect(find.textContaining('20 missing'), findsOneWidget);
    expect(find.text('Too few days to compare'), findsOneWidget);

    await tester.tap(find.text('Daily values'));
    await tester.pumpAndSettle();
    expect(find.text('No check-in'), findsNWidgets(20));
  });

  testWidgets('pattern insights open a detail with basis and feedback', (
    tester,
  ) async {
    final world = _World()..addNormalTwoWeeks();
    await _pump(tester, world);

    expect(find.text('Lower moods on days tagged exams'), findsOneWidget);
    expect(find.text('Better moods on days tagged friends'), findsOneWidget);
    expect(
      find.text('Not a diagnosis or medical advice.'),
      findsNWidgets(2),
      reason: 'on every insight card',
    );

    await tester.tap(find.text('Lower moods on days tagged exams'));
    await tester.pumpAndSettle();

    expect(find.text('Insight'), findsOneWidget);
    expect(
      find.text('Low mood on 4 of 5 days tagged exams, vs. 6 of 14 overall.'),
      findsOneWidget,
    );
    expect(find.text('High confidence'), findsOneWidget);
    expect(
      find.text('Based on 5 tagged days in the last 14 days'),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byTooltip('Helpful'));
    await tester.tap(find.byTooltip('Helpful'));
    await tester.pumpAndSettle();
    expect(
      world.insights.feedback['2026-12-09']!['low_tag-exams'],
      PromptFeedback.helpful,
    );
  });

  testWidgets('an unknown insight id says it is no longer current', (
    tester,
  ) async {
    await _pump(
      tester,
      _World()..addNormalTwoWeeks(),
      home: const InsightDetailScreen(insightId: 'low_tag-gone'),
    );
    expect(find.text('This insight is no longer current'), findsOneWidget);
  });

  testWidgets('landscape puts the chart beside the tag breakdown', (
    tester,
  ) async {
    final world = _World()..addNormalTwoWeeks();
    await _pump(tester, world, size: const Size(900, 420));

    final chart = tester.getTopLeft(find.text('Mood this week'));
    final tags = tester.getTopLeft(find.text('Mood by tag'));
    expect(tags.dx, greaterThan(chart.dx + 200));
    expect((tags.dy - chart.dy).abs(), lessThan(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('pull to refresh and the Refresh button both work', (
    tester,
  ) async {
    final world = _World()..addNormalTwoWeeks();
    await _pump(tester, world);

    await tester.fling(find.text('Mood this week'), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Refresh'));
    await tester.pumpAndSettle();

    expect(find.byType(MoodChart), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a small phone at 2x text size', (tester) async {
    final world = _World()..addNormalTwoWeeks();
    await _pump(tester, world, size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.text('Patterns'), 300);
    expect(tester.takeException(), isNull);
  });
}
