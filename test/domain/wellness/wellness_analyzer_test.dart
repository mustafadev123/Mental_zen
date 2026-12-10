import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/data/services/bundled_resources.dart';
import 'package:mental_zen/domain/models/reflective_prompt.dart';
import 'package:mental_zen/domain/models/wellness_insight.dart';
import 'package:mental_zen/domain/services/prompt_safety_filter.dart';
import 'package:mental_zen/domain/services/wellness/coping_strategies.dart';
import 'package:mental_zen/domain/services/wellness/vader.dart';
import 'package:mental_zen/domain/services/wellness/wellness_analyzer.dart';

const _sad = 'The exam was awful and I felt terrible and hopeless all night.';
const _happy = 'Had a lovely calm walk and felt happy and grateful.';
const _flat = 'Went to class and then made dinner.';

// Wednesday, Dec 9 2026.
final _now = DateTime(2026, 12, 9, 20);

String _day(int daysAgo) {
  final d = DateTime(2026, 12, 9 - daysAgo);
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}

WellnessEntry _entry(
  int daysAgo,
  String text, [
  List<String> tags = const [],
]) => WellnessEntry(localDate: _day(daysAgo), text: text, tags: tags);

void main() {
  final vader = Vader.fromTsv(
    File('assets/nlp/vader_lexicon.tsv').readAsStringSync(),
  );
  final analyzer = WellnessAnalyzer(vader);

  /// 4 negative "exams" entries and 4 positive "walk" entries on mixed days.
  List<WellnessEntry> examsAndWalks() => [
    _entry(1, _sad, ['exams']),
    _entry(3, _happy, ['walk']),
    _entry(5, _sad, ['exams']),
    _entry(8, _happy, ['walk']),
    _entry(10, _sad, ['exams']),
    _entry(13, _happy, ['walk']),
    _entry(16, _sad, ['exams']),
    _entry(18, _happy, ['walk']),
  ];

  test('abstains with too few entries, saying how many', () {
    final result = analyzer.analyze(examsAndWalks().take(5).toList(), _now);
    expect(result, isA<WellnessAbstain>());
    result as WellnessAbstain;
    expect(result.reason, WellnessAbstainReason.notEnoughEntries);
    expect((result.have, result.need), (5, 6));
  });

  test('finds a negative trigger tag with its basis and coping resource', () {
    final result = analyzer.analyze(examsAndWalks(), _now) as WellnessCards;
    final exams = result.cards.firstWhere((c) => c.key == 'trigger_exams');
    expect(exams.kind, WellnessKind.trigger);
    expect(exams.text, contains('"exams" tend to read more negative'));
    expect(exams.sampleSize, 4);
    expect(exams.basis, contains('across 4 entries tagged "exams"'));
    expect(exams.copingResourceId, 'nimh-stress');
    expect(exams.source, WellnessSource.onDevice);
    expect(exams.confidence, isNot(PromptConfidence.low));
    expect(result.entriesAnalyzed, 8);
  });

  test('at most 3 cards, at most 2 of a kind, all safe and cited', () {
    final catalog = BundledResources.parse(
      File(BundledResources.asset).readAsStringSync(),
    ).map((r) => r.id).toSet();
    expect(catalog, containsAll(CopingStrategies.resourceIds));

    final result = analyzer.analyze(examsAndWalks(), _now) as WellnessCards;
    expect(result.cards.length, lessThanOrEqualTo(3));
    for (final kind in WellnessKind.values) {
      expect(
        result.cards.where((c) => c.kind == kind).length,
        lessThanOrEqualTo(2),
      );
    }
    for (final card in result.cards) {
      expect(PromptSafetyFilter.statementViolation(card.text), isNull);
      expect(PromptSafetyFilter.wordCount(card.text), lessThanOrEqualTo(40));
      expect(catalog, contains(card.copingResourceId));
      expect(card.sampleSize, greaterThanOrEqualTo(3));
    }
    final scores = result.cards.map((c) => c.score).toList();
    expect(scores, orderedEquals([...scores]..sort((a, b) => b.compareTo(a))));
  });

  test('a weekday that reads differently is a pattern', () {
    // Sundays (Dec 6, Nov 29, Nov 22, Nov 15) are low; other days calm.
    final entries = [
      for (final ago in [3, 10, 17, 24]) _entry(ago, _sad),
      for (final ago in [1, 2, 5, 8, 12]) _entry(ago, _happy),
    ];
    final result = analyzer.analyze(entries, _now) as WellnessCards;
    final card = result.cards.single;
    expect(card.key, 'pattern_sunday');
    expect(
      card.text,
      'Your Sunday entries tend to read more negative than '
      'other days.',
    );
    expect(card.copingResourceId, CopingStrategies.defaultResource);
  });

  test('tags that appear together with a tone gap are a correlation', () {
    final entries = [
      for (final ago in [1, 4, 7]) _entry(ago, _sad, ['sleep', 'stress']),
      _entry(9, _flat, ['sleep']),
      for (final ago in [2, 5, 11, 14]) _entry(ago, _happy, ['friends']),
    ];
    final result = analyzer.analyze(entries, _now) as WellnessCards;
    final pair = result.cards.firstWhere(
      (c) => c.kind == WellnessKind.correlation,
    );
    expect(pair.key, 'correlation_sleep_stress');
    expect(pair.basis, startsWith('Together in 3 of 3 entries'));
    expect(pair.copingResourceId, 'nhlbi-sleep-habits');
  });

  test('abstains when nothing stands out', () {
    final entries = [
      for (var ago = 0; ago < 10; ago++)
        _entry(ago, _flat, [ago.isEven ? 'class' : 'home']),
    ];
    final result = analyzer.analyze(entries, _now) as WellnessAbstain;
    expect(result.reason, WellnessAbstainReason.noClearPattern);
  });

  test('a stricter threshold abstains instead of guessing', () {
    final strict = WellnessAnalyzer(vader, minScore: 5);
    expect(strict.analyze(examsAndWalks(), _now), isA<WellnessAbstain>());
  });

  test('recent crisis language escalates with no cards', () {
    final entries = [...examsAndWalks(), _entry(2, 'Some days I want to die.')];
    expect(analyzer.analyze(entries, _now), isA<WellnessCrisis>());
  });

  test('older crisis entries are left out, never analyzed', () {
    final entries = [
      ...examsAndWalks(),
      _entry(20, 'I thought about suicide that week.', ['exams']),
    ];
    final selection = analyzer.select(entries, _now);
    expect(selection.crisis, isFalse);
    expect(selection.entries, hasLength(8));
    expect(analyzer.analyze(entries, _now), isA<WellnessCards>());
  });

  test('only the last 30 days and non-empty entries count', () {
    final entries = [
      ...examsAndWalks().take(5),
      _entry(31, _sad, ['exams']),
      _entry(2, '   ', ['exams']),
      _entry(-1, _sad, ['exams']), // tomorrow
    ];
    final result = analyzer.analyze(entries, _now) as WellnessAbstain;
    expect(result.have, 5);
  });
}
