import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/models/reflective_prompt.dart';
import 'package:mental_zen/domain/services/baseline_prompts.dart';
import 'package:mental_zen/domain/services/crisis_safety.dart';
import 'package:mental_zen/domain/services/mood_validator.dart';
import 'package:mental_zen/domain/services/prompt_safety_filter.dart';
import 'package:mental_zen/domain/services/reflective_prompt_engine.dart';
import 'package:mental_zen/domain/services/streak.dart';

final today = DateTime(2026, 12, 9);
const engine = ReflectivePromptEngine();

/// A check-in [daysAgo] days before [today] (negative = future).
MoodCheckIn day(int daysAgo, int score, [List<String> tags = const []]) {
  final date = DateTime(today.year, today.month, today.day - daysAgo);
  return MoodCheckIn(
    score: score,
    localDate: MoodValidator.dateId(date),
    utcTimestamp: date.toUtc(),
    timezone: 'America/New_York',
    tags: tags,
  );
}

/// Scores oldest → newest, ending today.
List<MoodCheckIn> series(List<int> scores, [List<List<String>>? tags]) => [
  for (var i = 0; i < scores.length; i++)
    day(scores.length - 1 - i, scores[i], tags?[i] ?? const []),
];

void main() {
  group('Section 9 cases', () {
    test('normal: the exams pattern wins with high confidence', () {
      // 14 check-ins, 6 low and 5 high overall. exams on 5 days (4 low);
      // friends on 4 days (3 high). Interleaved so there is no trend.
      const e = ['exams'];
      const f = ['friends'];
      const none = <String>[];
      final decision = engine.decide(
        series(
          [2, 4, 1, 5, 3, 2, 4, 1, 4, 2, 5, 2, 3, 3],
          [e, f, e, f, none, e, none, none, f, e, none, none, f, e],
        ),
        today,
      );

      final first = decision.prompts[0];
      expect(first.pattern, PromptPattern.lowTag);
      expect(first.tag, 'exams');
      expect(first.score, closeTo(0.80 - 6 / 14, 1e-9)); // 0.37
      expect(first.confidence, PromptConfidence.high);
      expect(
        first.basis,
        'Low mood on 4 of 5 days tagged exams, vs. 6 of 14 overall.',
      );

      final second = decision.prompts[1];
      expect(second.pattern, PromptPattern.highTag);
      expect(second.tag, 'friends');
      expect(second.score, closeTo((0.75 - 5 / 14) * 0.8, 1e-9)); // 0.31
      expect(second.confidence, PromptConfidence.medium);
      expect(decision.abstainReason, isNull);
    });

    test('trend: slope -0.27/day gives a declining-trend question', () {
      final decision = engine.decide(
        series([4, 4, 4, 3, 3, 3, 2, 2, 2, 2]),
        today,
      );
      final prompt = decision.prompts.first;
      expect(prompt.pattern, PromptPattern.trendDown);
      expect(prompt.score, closeTo(0.2727, 1e-4));
      expect(prompt.basis, contains('0.27 points a day'));
      expect(prompt.question, endsWith('?'));
    });

    test('sparse: 5 check-ins abstain with a labelled general prompt', () {
      final decision = engine.decide(series([3, 2, 4, 3, 3]), today);
      expect(decision.abstainReason, AbstainReason.notEnoughCheckIns);
      expect(decision.progress, '5 of 7 check-ins');
      expect(decision.prompts, hasLength(BaselinePrompts.questions.length));
      expect(decision.prompts.every((p) => !p.isPersonal), isTrue);
      expect(
        decision.prompts.first.question,
        BaselinePrompts.questionFor(today),
      );
    });

    test('invalid: out-of-range and future entries are skipped', () {
      final decision = engine.decide([
        ...series([3, 3, 3, 3, 3, 3]),
        day(7, 0),
        day(8, 6),
        day(-1, 4),
      ], today);
      expect(decision.validCheckIns, 6);
      expect(decision.skippedCheckIns, 3);
      expect(decision.abstainReason, AbstainReason.notEnoughCheckIns);
      expect(
        decision.prompts.first.basis,
        contains('3 check-ins were skipped'),
      );
    });

    group('boundaries', () {
      test(
        'a tag on exactly 3 days with Lift 0.25 qualifies (0.15, medium)',
        () {
          // 12 check-ins, 5 low (5/12). Tag "a" on 3 days, 2 of them low:
          // 2/3 - 5/12 = 0.25.
          const a = ['a'];
          const none = <String>[];
          final decision = engine.decide(
            series(
              [2, 3, 2, 3, 2, 3, 2, 3, 2, 3, 3, 3],
              [a, a, none, none, a, none, none, none, none, none, none, none],
            ),
            today,
          );
          final prompt = decision.prompts.firstWhere((p) => p.tag == 'a');
          expect(prompt.pattern, PromptPattern.lowTag);
          expect(prompt.score, closeTo(0.15, 1e-9));
          expect(prompt.confidence, PromptConfidence.medium);
        },
      );

      test('Lift 0.24 does not qualify; 0.25 does', () {
        expect(ReflectivePromptEngine.tagConfidence(3, 0.24), isNull);
        expect(
          ReflectivePromptEngine.tagConfidence(3, 2 / 3 - 5 / 12),
          PromptConfidence.medium,
        );
        expect(ReflectivePromptEngine.tagConfidence(2, 0.9), isNull);
        expect(
          ReflectivePromptEngine.tagConfidence(5, 0.35),
          PromptConfidence.high,
        );
        expect(
          ReflectivePromptEngine.tagConfidence(4, 0.5),
          PromptConfidence.medium,
          reason: 'high needs 5 days',
        );
      });

      test('a slope of exactly -0.10 qualifies', () {
        final checkIns = series([4, 4, 3, 4, 3, 3, 3, 3, 3, 3, 3]);
        expect(
          ReflectivePromptEngine.leastSquaresSlope(checkIns),
          closeTo(-0.10, 1e-12),
        );
        final prompt = engine.decide(checkIns, today).prompts.first;
        expect(prompt.pattern, PromptPattern.trendDown);
        expect(prompt.score, closeTo(0.10, 1e-9));
        expect(prompt.confidence, PromptConfidence.medium);
      });

      test('a 13-day-old check-in counts; a 14-day-old one does not', () {
        final recent = [for (var i = 0; i < 6; i++) day(i, 3)];
        final at13 = engine.decide([...recent, day(13, 3)], today);
        final at14 = engine.decide([...recent, day(14, 3)], today);
        expect(at13.validCheckIns, 7);
        expect(at13.abstainReason, isNull);
        expect(at14.validCheckIns, 6);
        expect(at14.abstainReason, AbstainReason.notEnoughCheckIns);
      });

      test('missing days are gaps, not zeros, in the slope', () {
        // Same scores, with a 3-day gap: x is calendar days.
        final gapped = [day(12, 4), day(11, 4), day(3, 2), day(2, 2)];
        expect(
          ReflectivePromptEngine.leastSquaresSlope(gapped),
          closeTo(-18 / 82, 1e-9),
        );
        // Ignoring the gap (x = 0..3) would give -0.8.
        expect(
          ReflectivePromptEngine.leastSquaresSlope(gapped),
          isNot(closeTo(-0.8, 0.01)),
        );
      });
    });

    group('ties', () {
      // 10 check-ins, 3 low (days 0-2 of the window). Each tag is on 5 days
      // with all 3 low days: Lift 3/5 - 3/10 = 0.30, score 0.30.
      List<List<String>> tags(Set<int> alpha, Set<int> beta) => [
        for (var i = 0; i < 10; i++)
          [if (alpha.contains(i)) 'alpha', if (beta.contains(i)) 'beta'],
      ];
      const scores = [2, 2, 2, 3, 3, 3, 3, 3, 3, 3];

      test('same score: the most recently used tag wins', () {
        final decision = engine.decide(
          series(scores, tags({0, 1, 2, 3, 4}, {0, 1, 2, 5, 9})),
          today,
        );
        final tagPrompts = decision.prompts.where((p) => p.tag != null);
        expect(
          tagPrompts.map((p) => p.score),
          everyElement(closeTo(0.3, 1e-9)),
        );
        expect(decision.prompts.first.tag, 'beta');
      });

      test('same score and same last day: alphabetical order', () {
        final decision = engine.decide(
          series(scores, tags({0, 1, 2, 3, 9}, {0, 1, 2, 5, 9})),
          today,
        );
        expect(decision.prompts.first.tag, 'alpha');
        expect(decision.prompts[1].tag, 'beta');
      });
    });

    test('crisis: a crisis phrase in today\'s note means no prompt', () {
      final decision = engine.decide(
        series([3, 3, 3, 3, 3, 3, 3, 3]),
        today,
        todayNote: 'Some days I want to end my life',
      );
      expect(decision.isCrisis, isTrue);
      expect(decision.prompts, isEmpty);
    });

    test('counterexample: a correlated tag is asked about, not blamed', () {
      // gym shows up on already stressful days; the engine can only ask.
      const g = ['gym'];
      const none = <String>[];
      final decision = engine.decide(
        series(
          [2, 3, 2, 3, 2, 4, 3, 4, 3, 3],
          [g, none, g, g, g, none, none, none, g, none],
        ),
        today,
      );
      final prompt = decision.prompts.first;
      expect(prompt.tag, 'gym');
      expect(PromptSafetyFilter.violation(prompt.question), isNull);
      expect(prompt.question, isNot(contains('because')));
    });
  });

  test('eligible with no pattern: the steady-week template', () {
    final decision = engine.decide(series(List.filled(8, 3)), today);
    expect(decision.prompts.first.pattern, PromptPattern.steady);
    expect(decision.prompts.first.basis, contains('8 check-ins'));
    expect(decision.prompts.skip(1).every((p) => !p.isPersonal), isTrue);
  });

  test('every template and baseline question passes the safety filter', () {
    final decisions = [
      engine.decide(series([4, 4, 4, 3, 3, 3, 2, 2, 2, 2]), today),
      engine.decide(series([2, 2, 2, 2, 3, 3, 3, 4, 4, 4]), today),
      engine.decide(series(List.filled(8, 3)), today),
      engine.decide(
        series(
          [2, 2, 2, 4, 4, 4, 3, 3],
          [
            ['exams'],
            ['exams'],
            ['exams'],
            ['friends'],
            ['friends'],
            ['friends'],
            [],
            [],
          ],
        ),
        today,
      ),
    ];
    final questions = {
      for (final d in decisions) ...d.prompts.map((p) => p.question),
      ...BaselinePrompts.questions,
    };
    expect(
      questions.map((q) => (q, PromptSafetyFilter.violation(q))),
      everyElement(predicate<(String, String?)>((r) => r.$2 == null)),
    );
    for (final pattern in [
      PromptPattern.lowTag,
      PromptPattern.highTag,
      PromptPattern.trendDown,
      PromptPattern.trendUp,
      PromptPattern.steady,
    ]) {
      expect(
        decisions.expand((d) => d.prompts).any((p) => p.pattern == pattern),
        isTrue,
        reason: '$pattern covered',
      );
    }
  });

  group('PromptSafetyFilter', () {
    test('rejects diagnostic, causal and absolute wording', () {
      expect(PromptSafetyFilter.passes('You seem depressed lately?'), isFalse);
      expect(
        PromptSafetyFilter.passes('Exams cause your low moods?'),
        isTrue,
        reason: '"cause" alone is a word the list does not ban',
      );
      expect(PromptSafetyFilter.passes('Is it because of exams?'), isFalse);
      expect(PromptSafetyFilter.passes('Why do you always feel low?'), isFalse);
      expect(PromptSafetyFilter.passes('Signs of depression.'), isFalse);
    });

    test('must be a question of at most 40 words', () {
      expect(PromptSafetyFilter.passes('Write about your day.'), isFalse);
      expect(PromptSafetyFilter.passes('${'word ' * 40}ok?'), isFalse);
      expect(PromptSafetyFilter.passes('${'word ' * 39}ok?'), isTrue);
    });
  });

  group('BaselinePrompts', () {
    test('rotates by day of year mod 10', () {
      expect(BaselinePrompts.dayOfYear(DateTime(2026)), 1);
      expect(BaselinePrompts.dayOfYear(DateTime(2026, 12, 9)), 343);
      expect(BaselinePrompts.indexFor(DateTime(2026, 12, 9)), 3);
      expect(
        BaselinePrompts.questionFor(DateTime(2026, 12, 10)),
        BaselinePrompts.questions[4],
      );
      final rotation = BaselinePrompts.rotationFrom(DateTime(2026, 12, 9));
      expect(rotation.first.question, BaselinePrompts.questions[3]);
      expect(rotation.map((p) => p.key).toSet(), hasLength(10));
    });
  });

  group('Streak', () {
    test('counts consecutive days ending today', () {
      expect(Streak.current(series([3, 3, 3]), today), 3);
    });

    test('a missing today still counts up to yesterday', () {
      expect(Streak.current([day(1, 3), day(2, 3)], today), 2);
    });

    test('a gap ends the streak', () {
      expect(Streak.current([day(0, 3), day(2, 3)], today), 1);
      expect(Streak.current(const [], today), 0);
    });
  });

  group('CrisisSafety', () {
    test('matches crisis language without overmatching', () {
      expect(
        CrisisSafety.containsCrisisPhrase('I want to kill myself'),
        isTrue,
      );
      expect(CrisisSafety.containsCrisisPhrase('I had a calm day'), isFalse);
    });
  });
}
