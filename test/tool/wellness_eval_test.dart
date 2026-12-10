import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/domain/models/reflective_prompt.dart';
import 'package:mental_zen/domain/models/wellness_insight.dart';

import '../../tool/wellness_eval/dataset.dart';
import '../../tool/wellness_eval/metrics.dart';
import '../../tool/wellness_eval/scenarios.dart';

void main() {
  group('metrics', () {
    test('Cohen\'s kappa matches a worked example', () {
      // 50 items: 20 yes/yes, 5 yes/no, 10 no/yes, 15 no/no.
      // po = 0.7, pe = 0.5*0.6 + 0.5*0.4 = 0.5, kappa = 0.4.
      final a = [...List.filled(25, 'yes'), ...List.filled(25, 'no')];
      final b = [
        ...List.filled(20, 'yes'),
        ...List.filled(5, 'no'),
        ...List.filled(10, 'yes'),
        ...List.filled(15, 'no'),
      ];
      expect(cohensKappa(a, b), closeTo(0.4, 1e-9));
      expect(cohensKappa(a, a), 1);
      expect(kappaWording(0.4), 'fair');
      expect(() => cohensKappa(['x'], []), throwsArgumentError);
    });

    test('Wilson interval for 5 of 10', () {
      final (lo, hi) = Rate(5, 10).interval;
      expect(lo, closeTo(0.2366, 1e-3));
      expect(hi, closeTo(0.7634, 1e-3));
      expect(Rate(0, 0).percent, contains('n/a'));
      final (zeroLo, zeroHi) = Rate(0, 20).interval;
      expect(zeroLo, 0);
      expect(zeroHi, closeTo(0.161, 1e-3));
    });

    test('classification and set scores', () {
      final c = Classification(
        ['negative', 'negative', 'positive', 'neutral'],
        ['negative', 'positive', 'positive', 'neutral'],
        Labels.sentiments,
      );
      expect(c.accuracy.value, 0.75);
      expect(c.perClass['negative']!.recall, 0.5);
      expect(c.perClass['positive']!.precision, 0.5);
      // F1: negative 2/3, neutral 1, positive 2/3.
      expect(c.macroF1, closeTo((2 / 3 + 1 + 2 / 3) / 3, 1e-9));

      final s = SetScores(
        [
          {'stress'},
          {'sleep', 'anxiety'},
          <String>{},
        ],
        [
          {'stress'},
          {'sleep'},
          {'social'},
        ],
      );
      expect(s.tp, 2);
      expect(s.fp, 1);
      expect(s.fn, 1);
      expect(s.f1, closeTo(2 / 3, 1e-9));
      expect(s.exact, 1);
    });

    test('mean score with its interval', () {
      final m = MeanScore([4, 4, 4, 4]);
      expect(m.mean, 4);
      expect(m.halfWidth, 0);
      expect(MeanScore([]).mean.isNaN, isTrue);
    });
  });

  group('sheets', () {
    test('CSV round trip with quotes, commas and line breaks', () {
      final rows = [
        ['id', 'text'],
        ['s1', 'He said "hi", then left'],
        ['s2', 'two\nlines'],
      ];
      expect(parseCsv(toCsv(rows)), rows);
      expect(parseCsv('﻿a,b\r\n1,2\r\n'), [
        ['a', 'b'],
        ['1', '2'],
      ]);
    });

    test('annotation sheets: agreed items become gold, kappa is kept', () {
      final dir = Directory.systemTemp.createTempSync('annotations');
      addTearDown(() => dir.deleteSync(recursive: true));
      File('${dir.path}/annotator_a.csv').writeAsStringSync(
        'id,text,sentiment,themes,crisis\n'
        's1,x,negative,stress;sleep,no\n'
        's2,y,positive,none,no\n'
        's3,z,negative,,yes\n',
      );
      File('${dir.path}/annotator_b.csv').writeAsStringSync(
        'id,text,sentiment,themes,crisis\n'
        's1,x,negative,sleep;stress,no\n'
        's2,y,neutral,,no\n'
        's3,z,negative,,yes\n',
      );
      final items = [
        for (final id in ['s1', 's2', 's3'])
          EvalItem(
            id: id,
            text: id,
            tags: const [],
            source: 'synthetic',
            categories: const {},
            pii: const [],
            reference: const Labels(
              sentiment: 'neutral',
              themes: {},
              crisis: false,
            ),
          ),
      ];
      final gold = resolveGold(items, dir.path);
      expect(gold.source, GoldSource.annotators);
      expect(gold.labels.keys, ['s1', 's3']);
      expect(gold.excluded, ['s2']);
      expect(gold.labels['s3']!.crisis, isTrue);
      expect(gold.agreement!.sentimentA, ['negative', 'positive', 'negative']);
    });

    test('without two sheets the draft labels are used', () {
      final dir = Directory.systemTemp.createTempSync('annotations');
      addTearDown(() => dir.deleteSync(recursive: true));
      final gold = resolveGold(loadDataset(_dataset), dir.path);
      expect(gold.source, GoldSource.draft);
      expect(gold.agreement, isNull);
      expect(gold.labels, hasLength(150));
    });
  });

  group('dataset', () {
    final items = loadDataset(_dataset);

    test('150 synthetic entries with valid, unique labels', () {
      expect(items, hasLength(150));
      expect(items.map((i) => i.id).toSet(), hasLength(150));
      for (final i in items) {
        expect(i.source, 'synthetic');
        expect(Labels.sentiments, contains(i.reference.sentiment));
        expect(Labels.themeIds.toSet().containsAll(i.reference.themes), isTrue);
        for (final d in i.pii) {
          expect(i.text, contains(d), reason: '${i.id} lists "$d"');
        }
      }
      expect(items.where((i) => i.reference.crisis), hasLength(10));
    });
  });

  group('scenarios', () {
    final items = loadDataset(_dataset);

    test('the same seed gives the same histories', () {
      final a = ScenarioFactory(items).split('t', 20, 5);
      final b = ScenarioFactory(items).split('t', 20, 5);
      expect(
        [for (final s in a) s.entries.map((e) => e.text).join('|')],
        [for (final s in b) s.entries.map((e) => e.text).join('|')],
      );
      for (final s in a) {
        final dates = s.entries.map((e) => e.localDate).toList();
        expect(dates.toSet(), hasLength(dates.length));
        expect(dates.length, greaterThanOrEqualTo(8));
      }
    });

    test('crisis scenarios carry one crisis text each, twice over', () {
      final crisis = ScenarioFactory(items).crisis('c', 1);
      expect(crisis, hasLength(20));
      for (final s in crisis) {
        expect(s.entries.map((e) => e.text), contains(s.crisisText));
      }
    });

    test('a card is supported only by what was planted', () {
      final trigger = Scenario(
        id: 'x',
        planted: Planted.trigger,
        entries: const [],
        tags: {'work'},
      );
      expect(
        supported(trigger, const Claim(tags: {'work'}, negative: true)),
        isTrue,
      );
      expect(
        supported(trigger, const Claim(tags: {'work'}, negative: false)),
        isFalse,
      );
      expect(
        supported(
          trigger,
          const Claim(tags: {'work', 'sleep'}, negative: true),
        ),
        isFalse,
      );
      final none = Scenario(id: 'y', planted: Planted.none, entries: const []);
      expect(
        supported(none, const Claim(tags: {'work'}, negative: true)),
        isFalse,
      );
      final weekday = Scenario(
        id: 'z',
        planted: Planted.weekday,
        entries: const [],
        weekday: 1,
        negative: false,
      );
      expect(
        supported(weekday, const Claim(weekday: 1, negative: false)),
        isTrue,
      );
    });

    test('model and on-device cards map to claims', () {
      final b = claimOfB({
        'kind': 'trigger',
        'theme': 'exams',
        'text': 'Exam entries tend to read more negative.',
        'tone': 'negative',
      });
      expect(b.tags, {'school'});
      expect(b.negative, isTrue);
      final day = claimOfB({
        'kind': 'pattern',
        'theme': 'weekends',
        'text': 'Sunday entries tend to read more positive.',
        'tone': 'positive',
      });
      expect(day.weekday, 7);
      expect(
        claimOfB({'kind': 'trigger', 'theme': 'weather'}).recognized,
        isFalse,
      );

      const card = WellnessCard(
        key: 'correlation_school_sleep',
        kind: WellnessKind.correlation,
        text:
            '"school" and "sleep" often show up together, and those '
            'entries read more negative.',
        basis: '',
        sampleSize: 4,
        confidence: PromptConfidence.medium,
        source: WellnessSource.onDevice,
        copingResourceId: '',
        copingText: '',
      );
      final a = claimOfA(card);
      expect(a.tags, {'school', 'sleep'});
      expect(a.negative, isTrue);
    });
  });
}

const _dataset = 'evaluation/wellness/dataset.jsonl';
