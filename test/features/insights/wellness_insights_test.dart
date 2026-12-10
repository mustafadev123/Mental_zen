import 'dart:io';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mental_zen/core/providers/core_providers.dart';
import 'package:mental_zen/core/providers/repository_providers.dart';
import 'package:mental_zen/core/providers/telemetry_providers.dart';
import 'package:mental_zen/domain/models/app_config.dart';
import 'package:mental_zen/core/routing/app_routes.dart';
import 'package:mental_zen/core/theme/app_theme.dart';
import 'package:mental_zen/data/services/bundled_resources.dart';
import 'package:mental_zen/domain/models/journal_entry.dart';
import 'package:mental_zen/domain/models/user_profile.dart';
import 'package:mental_zen/domain/services/wellness/vader.dart';
import 'package:mental_zen/domain/services/wellness/wellness_model.dart';
import 'package:mental_zen/features/auth/application/auth_providers.dart';
import 'package:mental_zen/features/insights/application/wellness_providers.dart';
import 'package:mental_zen/features/insights/presentation/wellness_section.dart';
import 'package:mental_zen/features/privacy/application/key_providers.dart';
import 'package:mental_zen/features/privacy/presentation/privacy_screen.dart';
import 'package:mental_zen/features/resources/presentation/crisis_support_card.dart';

import '../../support/fakes.dart';

final _now = DateTime(2026, 12, 9, 21);
const _sad = 'The exam was awful and I felt terrible and hopeless all night.';
const _happy =
    'Had a lovely calm walk with Sarah Lee in Atlanta and felt happy.';

class _FakeModel implements WellnessModelClient {
  List<Map<String, Object?>>? sent;
  WellnessModelReply reply = const WellnessModelReply(crisis: false, cards: []);
  WellnessModelFailure? failure;

  @override
  Future<WellnessModelReply> analyze(List<Map<String, Object?>> entries) async {
    sent = entries;
    if (failure != null) throw WellnessModelException(failure!);
    return reply;
  }
}

class _World {
  _World(AiConsent consent)
    : profiles = InMemoryProfileRepository(
        UserProfile(uid: 'alice', timezone: 'UTC', aiConsent: consent),
      );

  final InMemoryProfileRepository profiles;
  final journal = InMemoryJournalRepository();
  final insights = InMemoryInsightRepository();
  final model = _FakeModel();
  var _id = 0;

  void entry(int daysAgo, String body, [List<String> tags = const []]) {
    final d = DateTime(2026, 12, 9 - daysAgo);
    final id = 'e${_id++}';
    journal.entries[id] = JournalEntry(
      id: id,
      body: body,
      tags: tags,
      localDate:
          '${d.year}-${d.month.toString().padLeft(2, '0')}-'
          '${d.day.toString().padLeft(2, '0')}',
      version: 1,
    );
  }

  /// 4 negative "exams" entries, 4 positive "walk" entries.
  void examsAndWalks() {
    for (final ago in [1, 5, 10, 16]) {
      entry(ago, _sad, ['exams']);
    }
    for (final ago in [3, 8, 13, 18]) {
      entry(ago, _happy, ['walk']);
    }
  }

  AiConsent get consent => profiles.profile!.aiConsent;
}

final _vader = Vader.fromTsv(
  File('assets/nlp/vader_lexicon.tsv').readAsStringSync(),
);
final _catalog = BundledResources.parse(
  File(BundledResources.asset).readAsStringSync(),
);

Future<void> _pump(
  WidgetTester tester,
  _World world, {
  Widget? home,
  Size size = const Size(420, 2400),
  double textScale = 1,
  bool modelEnabled = true,
}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authStateProvider.overrideWith((ref) => Stream<User?>.value(null)),
        currentUidProvider.overrideWithValue('alice'),
        clockProvider.overrideWithValue(FixedClock(_now)),
        journalRepositoryProvider.overrideWithValue(world.journal),
        insightRepositoryProvider.overrideWithValue(world.insights),
        profileRepositoryProvider.overrideWithValue(world.profiles),
        resourceRepositoryProvider.overrideWithValue(
          InMemoryResourceRepository(_catalog),
        ),
        vaderProvider.overrideWith((ref) async => _vader),
        wellnessModelClientProvider.overrideWithValue(world.model),
        timezoneSourceProvider.overrideWithValue(const FixedTimezone()),
        keyVaultProvider.overrideWithValue(FakeKeyVault()),
        currentAppConfigProvider.overrideWithValue(
          AppConfig(insightsModelEnabled: modelEnabled),
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark,
        onGenerateRoute: AppRoutes.onGenerateRoute,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home:
            home ??
            const Scaffold(
              body: SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: WellnessInsightsSection(),
              ),
            ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('off by default; opting in on the consent screen shows cards', (
    tester,
  ) async {
    final world = _World(const AiConsent())..examsAndWalks();
    await _pump(tester, world);

    expect(find.text('Wellness Insights are off'), findsOneWidget);
    expect(find.textContaining('tend to read'), findsNothing);

    await _tap(tester, find.text('Learn more'));
    expect(
      find.text('Patterns in your journal, if you want them'),
      findsOneWidget,
    );
    await _tap(tester, find.text('Turn on Wellness Insights'));

    expect(world.consent.insights, isTrue);
    expect(world.consent.insightsModel, isFalse);
    expect(
      find.textContaining('"exams" tend to read more negative'),
      findsOneWidget,
    );
    expect(find.text('Ask the AI model'), findsNothing);
  });

  testWidgets('a card shows basis, sample size, confidence and coping', (
    tester,
  ) async {
    final world = _World(const AiConsent(insights: true))..examsAndWalks();
    await _pump(tester, world);

    expect(
      find.text(
        'From 8 entries in the last 30 days, analyzed on this '
        'device.',
      ),
      findsOneWidget,
    );
    final card = find.ancestor(
      of: find.textContaining('"exams" tend to read more negative'),
      matching: find.byType(WellnessInsightCard),
    );
    Finder inCard(Finder f) => find.descendant(of: card, matching: f);
    expect(inCard(find.text('Possible trigger')), findsOneWidget);
    expect(inCard(find.text('On-device analysis')), findsOneWidget);
    expect(
      inCard(find.textContaining('across 4 entries tagged "exams"')),
      findsOneWidget,
    );
    expect(inCard(find.textContaining('Based on 4 entries ·')), findsOneWidget);
    expect(inCard(find.textContaining('Not a diagnosis')), findsOneWidget);

    final stress = _catalog.firstWhere((r) => r.id == 'nimh-stress');
    await _tap(tester, inCard(find.textContaining(stress.title)));
    expect(find.text('Open source'), findsOneWidget);
  });

  testWidgets('too few entries says how many are needed', (tester) async {
    final world = _World(const AiConsent(insights: true));
    for (final ago in [1, 2, 3]) {
      world.entry(ago, _sad, ['exams']);
    }
    await _pump(tester, world);
    expect(find.text('Not enough entries yet (3 of 6)'), findsOneWidget);
  });

  testWidgets('recent crisis language shows support and no insights', (
    tester,
  ) async {
    final world = _World(const AiConsent(insights: true, insightsModel: true))
      ..examsAndWalks();
    world.entry(0, 'I keep thinking I would be better off dead.');
    await _pump(tester, world);

    expect(find.byType(CrisisSupportCard), findsOneWidget);
    expect(find.byType(WellnessInsightCard), findsNothing);
    expect(find.text('Ask the AI model'), findsNothing);
  });

  testWidgets('paused shows nothing until resumed', (tester) async {
    final world = _World(const AiConsent(insights: true, insightsPaused: true))
      ..examsAndWalks();
    await _pump(tester, world);

    expect(find.text('Wellness Insights are paused'), findsOneWidget);
    expect(find.byType(WellnessInsightCard), findsNothing);
    await _tap(tester, find.text('Resume'));
    expect(world.consent.insightsPaused, isFalse);
    expect(find.byType(WellnessInsightCard), findsWidgets);
  });

  testWidgets('the AI model gets redacted text and only safe cards show', (
    tester,
  ) async {
    final world = _World(const AiConsent(insights: true, insightsModel: true))
      ..examsAndWalks();
    world.model.reply = const WellnessModelReply(
      crisis: false,
      cards: [
        {
          'kind': 'pattern',
          'theme': 'sleep',
          'text': 'Late-night entries tend to sound more tired.',
          'basis': '5 of 8 entries written late mention being tired.',
          'supportCount': 5,
          'confidence': 'medium',
          'tone': 'negative',
        },
        {
          'kind': 'trigger',
          'theme': 'exams',
          'text': 'You are clearly anxious because of exams.',
          'basis': 'x',
          'supportCount': 4,
          'confidence': 'high',
          'tone': 'negative',
        },
      ],
    );
    await _pump(tester, world);
    expect(world.model.sent, isNull, reason: 'nothing is sent until asked');

    await _tap(tester, find.text('Ask the AI model'));
    final sent = world.model.sent!;
    expect(sent, hasLength(8));
    for (final e in sent) {
      expect(e.keys, unorderedEquals(['weekday', 'tags', 'text']));
      expect(e['text'], isNot(contains('Sarah')));
      expect(e['text'], isNot(contains('Atlanta')));
    }
    expect(
      find.text('Sent 8 entries with 8 personal details removed.'),
      findsOneWidget,
    );
    expect(
      find.text('Late-night entries tend to sound more tired.'),
      findsOneWidget,
    );
    expect(find.textContaining('clearly anxious'), findsNothing);
    expect(find.text('AI model'), findsWidgets);
  });

  testWidgets('a model failure leaves on-device insights working', (
    tester,
  ) async {
    final world = _World(const AiConsent(insights: true, insightsModel: true))
      ..examsAndWalks();
    world.model.failure = WellnessModelFailure.unavailable;
    await _pump(tester, world);

    await _tap(tester, find.text('Ask the AI model'));
    expect(find.textContaining('The AI model is unavailable'), findsOneWidget);
    expect(find.byType(WellnessInsightCard), findsWidgets);
  });

  testWidgets('fits a small phone at 2x text', (tester) async {
    final world = _World(const AiConsent(insights: true, insightsModel: true))
      ..examsAndWalks();
    await _pump(tester, world, size: const Size(320, 640), textScale: 2);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the Remote Config kill switch hides the AI model', (
    tester,
  ) async {
    final world = _World(const AiConsent(insights: true, insightsModel: true))
      ..examsAndWalks();
    await _pump(tester, world, modelEnabled: false);
    expect(find.text('Ask the AI model'), findsNothing);
    expect(find.textContaining('switched off for now'), findsOneWidget);
    expect(world.model.sent, isNull);
  });

  group('Privacy and data', () {
    testWidgets('AI toggles update consent; delete clears derived insights', (
      tester,
    ) async {
      final world = _World(const AiConsent(insights: true))..examsAndWalks();
      await _pump(tester, world, home: const PrivacyScreen());

      await _tap(tester, find.text('Allow the AI model'));
      expect(world.consent.insightsModel, isTrue);
      await _tap(tester, find.text('Pause Wellness Insights'));
      expect(world.consent.insightsPaused, isTrue);
      await _tap(tester, find.text('Reflective prompts'));
      expect(world.consent.prompts, isFalse);

      await _tap(tester, find.text('Delete derived insights'));
      expect(find.text('Delete derived insights?'), findsOneWidget);
      await _tap(tester, find.widgetWithText(FilledButton, 'Delete'));
      expect(world.insights.deleteAllCalls, 1);
      expect(find.text('Derived insights deleted.'), findsOneWidget);

      await _tap(tester, find.text('Wellness Insights'));
      expect(world.consent.insights, isFalse);
      expect(world.consent.insightsModel, isFalse);
    });

    testWidgets('turning Wellness Insights on goes through consent', (
      tester,
    ) async {
      final world = _World(const AiConsent());
      await _pump(tester, world, home: const PrivacyScreen());
      await _tap(tester, find.text('Wellness Insights'));
      expect(find.text('Turn on Wellness Insights'), findsOneWidget);
      expect(world.consent.insights, isFalse);
    });
  });
}
