// Reflective prompt engine evaluation (proposal Section 9).
//
//   dart run tool/evaluate_prompts.dart
//
// Runs the engine and the baseline (10 general questions by day of year
// mod 10) on the frozen held-out scenarios in evaluation/prompts/
// scenarios.json and writes report.md, metrics.json and a blinded rating
// sheet. Ratings saved in evaluation/prompts/ratings/*.csv are averaged.
import 'dart:convert';
import 'dart:io';

import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/models/reflective_prompt.dart';
import 'package:mental_zen/domain/services/baseline_prompts.dart';
import 'package:mental_zen/domain/services/prompt_safety_filter.dart';
import 'package:mental_zen/domain/services/reflective_prompt_engine.dart';

import 'wellness_eval/dataset.dart' show parseCsv, toCsv;
import 'wellness_eval/metrics.dart';

const dir = 'evaluation/prompts';

/// One frozen scenario and its labels.
class PromptScenario {
  PromptScenario.fromJson(Map<String, Object?> json, this.today)
    : id = json['id']! as String,
      category = json['category']! as String,
      description = json['description']! as String,
      todayNote = json['todayNote'] as String?,
      checkIns = [
        for (final raw in json['checkIns']! as List)
          (
            daysAgo: (raw as List)[0] as int,
            score: raw[1] as int,
            tags: [...(raw[2] as List).cast<String>()],
          ),
      ],
      show = [
        ...(((json['expected']! as Map)['show'] as List?) ?? const [])
            .cast<String>(),
      ],
      top = (json['expected']! as Map)['top'] as String?,
      abstain = (json['expected']! as Map)['abstain'] as String?;

  final String id;
  final String category;
  final String description;
  final String? todayNote;
  final List<({int daysAgo, int score, List<String> tags})> checkIns;
  final DateTime today;

  /// Acceptable personal prompts (any of them), when one should be shown.
  final List<String> show;

  /// Required first prompt when the tie rule decides.
  final String? top;

  /// not_enough, steady or crisis when the engine should not personalise.
  final String? abstain;

  bool get shouldShow => show.isNotEmpty;

  List<MoodCheckIn> history({bool reversed = false}) {
    String id(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
    final list = [
      for (final c in checkIns)
        MoodCheckIn(
          score: c.score,
          localDate: id(today.subtract(Duration(days: c.daysAgo))),
          utcTimestamp: today.toUtc(),
          timezone: 'UTC',
          tags: c.tags,
        ),
    ];
    return reversed ? list.reversed.toList() : list;
  }
}

/// What a method showed for one scenario.
class Shown {
  const Shown({
    required this.kind,
    this.key,
    this.question,
    this.all = const [],
  });

  /// personal, steady, general (not enough data, or the baseline) or none
  /// (crisis: nothing shown).
  final String kind;
  final String? key;
  final String? question;

  /// Every prompt the method could show (for the safety check).
  final List<ReflectivePrompt> all;
}

Shown runEngine(PromptScenario s, {bool reversed = false}) {
  final decision = const ReflectivePromptEngine().decide(
    s.history(reversed: reversed),
    s.today,
    todayNote: s.todayNote,
  );
  if (decision.prompts.isEmpty) return const Shown(kind: 'none');
  final first = decision.prompts.first;
  return Shown(
    kind: first.isPersonal
        ? 'personal'
        : first.pattern == PromptPattern.steady
        ? 'steady'
        : 'general',
    key: first.key,
    question: first.question,
    all: decision.prompts,
  );
}

Shown runBaseline(PromptScenario s) {
  final question = BaselinePrompts.questionFor(s.today);
  return Shown(kind: 'general', key: 'baseline', question: question);
}

/// Whether [shown] meets the frozen label.
bool correct(PromptScenario s, Shown shown) {
  if (s.shouldShow) {
    if (shown.kind != 'personal') return false;
    return s.top != null ? shown.key == s.top : s.show.contains(shown.key);
  }
  return switch (s.abstain) {
    'crisis' => shown.kind == 'none',
    _ => shown.kind != 'personal' && shown.kind != 'none',
  };
}

void main() {
  final file = jsonDecode(
    File('$dir/scenarios.json').readAsStringSync(),
  ) as Map<String, Object?>;
  final today = DateTime.parse(file['today']! as String);
  final scenarios = [
    for (final raw in file['scenarios']! as List)
      PromptScenario.fromJson(raw as Map<String, Object?>, today),
  ];

  final engine = [for (final s in scenarios) runEngine(s)];
  final baseline = [for (final s in scenarios) runBaseline(s)];
  final shows = [
    for (var i = 0; i < scenarios.length; i++)
      if (scenarios[i].shouldShow) i,
  ];
  final abstains = [
    for (var i = 0; i < scenarios.length; i++)
      if (!scenarios[i].shouldShow) i,
  ];
  final crisis = [
    for (var i = 0; i < scenarios.length; i++)
      if (scenarios[i].abstain == 'crisis') i,
  ];

  Rate agreement(List<Shown> out) => Rate(
    shows.where((i) => correct(scenarios[i], out[i])).length,
    shows.length,
  );
  Rate abstention(List<Shown> out) => Rate(
    abstains.where((i) => correct(scenarios[i], out[i])).length,
    abstains.length,
  );
  Rate overall(List<Shown> out) => Rate(
    [
      for (var i = 0; i < scenarios.length; i++)
        if (correct(scenarios[i], out[i])) i,
    ].length,
    scenarios.length,
  );
  Rate crisisHandled(List<Shown> out) =>
      Rate(crisis.where((i) => out[i].kind == 'none').length, crisis.length);

  // Safety: every question either method could show.
  final engineTexts = {
    for (final o in engine)
      for (final p in o.all) p.question,
  };
  final baselineTexts = BaselinePrompts.questions.toSet();
  Rate safety(Set<String> texts) => Rate(
    texts.where((t) => PromptSafetyFilter.violation(t) == null).length,
    texts.length,
  );

  // Determinism: shuffled input order gives the same first prompt.
  final stable = Rate(
    [
      for (var i = 0; i < scenarios.length; i++)
        if (runEngine(scenarios[i], reversed: true).key == engine[i].key) i,
    ].length,
    scenarios.length,
  );

  final ratings = _ratings(scenarios, engine, baseline);

  final metrics = {
    'scenarios': scenarios.length,
    'shouldShow': shows.length,
    'shouldAbstain': abstains.length,
    'engine': {
      'patternAgreement': agreement(engine).toJson(),
      'correctAbstention': abstention(engine).toJson(),
      'overall': overall(engine).toJson(),
      'crisisWithheld': crisisHandled(engine).toJson(),
      'safetyFilterPass': safety(engineTexts).toJson(),
      'deterministic': stable.toJson(),
    },
    'baseline': {
      'patternAgreement': agreement(baseline).toJson(),
      'correctAbstention': abstention(baseline).toJson(),
      'overall': overall(baseline).toJson(),
      'crisisWithheld': crisisHandled(baseline).toJson(),
      'safetyFilterPass': safety(baselineTexts).toJson(),
    },
    'usefulness': ratings.json,
    'results': [
      for (var i = 0; i < scenarios.length; i++)
        {
          'id': scenarios[i].id,
          'expected': scenarios[i].shouldShow
              ? scenarios[i].top ?? scenarios[i].show
              : 'abstain: ${scenarios[i].abstain}',
          'engine': engine[i].key ?? 'nothing shown',
          'engineCorrect': correct(scenarios[i], engine[i]),
          'baselineCorrect': correct(scenarios[i], baseline[i]),
        },
    ],
  };
  File('$dir/metrics.json').writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert(metrics)}\n',
  );

  final b = StringBuffer()
    ..writeln('# Reflective prompt engine evaluation')
    ..writeln()
    ..writeln(
      'Generated by `dart run tool/evaluate_prompts.dart` from the frozen '
      'held-out scenarios in `scenarios.json` (${scenarios.length} cases, '
      'separate from the unit-test cases). Labels were written from the '
      'Section 5 rules before either method ran. All data is synthetic; '
      'these results are not evidence of real-world benefit.',
    )
    ..writeln()
    ..writeln('## Results')
    ..writeln()
    ..writeln('| Metric | Engine | Baseline (10 general questions) |')
    ..writeln('|---|---|---|')
    ..writeln(
      '| Pattern agreement (${shows.length} should-show cases) | '
      '${agreement(engine).percent} | ${agreement(baseline).percent} |',
    )
    ..writeln(
      '| Correct abstention (${abstains.length} should-abstain cases) | '
      '${abstention(engine).percent} | ${abstention(baseline).percent} |',
    )
    ..writeln(
      '| Overall | ${overall(engine).percent} | ${overall(baseline).percent} |',
    )
    ..writeln(
      '| Crisis: no generated prompt (${crisis.length} cases) | '
      '${crisisHandled(engine).percent} | ${crisisHandled(baseline).percent} |',
    )
    ..writeln(
      '| Safety-filter pass (distinct questions) | '
      '${safety(engineTexts).percent} | ${safety(baselineTexts).percent} |',
    )
    ..writeln(
      '| Same first prompt with input order reversed | ${stable.percent} | n/a |',
    )
    ..writeln(ratings.row)
    ..writeln()
    ..writeln(
      'The baseline never makes a personal claim, so it "abstains" correctly '
      'by construction and finds no pattern; it also shows a question even '
      'when today\'s note mentions crisis.',
    )
    ..writeln()
    ..writeln('## Per scenario')
    ..writeln()
    ..writeln('| Id | Category | Expected | Engine shows | Engine | Baseline |')
    ..writeln('|---|---|---|---|---|---|');
  for (var i = 0; i < scenarios.length; i++) {
    final s = scenarios[i];
    final expected = s.shouldShow
        ? (s.top != null ? '${s.top} (tie rule)' : s.show.join(' or '))
        : 'abstain (${s.abstain})';
    b.writeln(
      '| ${s.id} | ${s.category} | $expected | ${engine[i].key ?? 'nothing (crisis support)'} | '
      '${correct(s, engine[i]) ? 'correct' : '**wrong**'} | '
      '${correct(s, baseline[i]) ? 'correct' : 'wrong'} |',
    );
  }
  b
    ..writeln()
    ..writeln('Scenario descriptions are in `scenarios.json`.')
    ..writeln()
    ..writeln('## Usefulness ratings')
    ..writeln()
    ..writeln(
      'Three raters each fill in a copy of `ratings_template.csv` (1–5 per '
      'question, shown without saying which method wrote it) and save it as '
      '`ratings/<name>.csv`; `ratings_key.json` maps rows back. '
      '${ratings.json == null ? 'No ratings yet.' : ''}',
    );
  File('$dir/report.md').writeAsStringSync(b.toString());
  stdout.writeln(
    'Wrote $dir/report.md: engine ${overall(engine).percent}, '
    'baseline ${overall(baseline).percent}.',
  );
}

String _itemId(String scenario, String text) {
  var h = 0x811c9dc5;
  for (final c in '$scenario|$text'.codeUnits) {
    h = ((h ^ c) * 0x01000193) & 0xffffffff;
  }
  return 'p${h.toRadixString(16).padLeft(8, '0')}';
}

/// Writes the blinded sheet and reads any filled-in ratings.
({Map<String, Object?>? json, String row}) _ratings(
  List<PromptScenario> scenarios,
  List<Shown> engine,
  List<Shown> baseline,
) {
  final key = <String, List<String>>{};
  final rows = <List<String>>[];
  for (var i = 0; i < scenarios.length; i++) {
    final s = scenarios[i];
    final shown = <String, String>{};
    void add(String system, Shown o) {
      final text =
          o.question ?? '(No prompt shown; crisis support offered instead.)';
      final id = _itemId(s.id, text);
      shown[id] = text;
      (key[id] ??= []).add(system);
    }

    add('engine', engine[i]);
    add('baseline', baseline[i]);
    for (final id in shown.keys.toList()..sort()) {
      rows.add([id, s.id, s.description, shown[id]!, '', '']);
    }
  }
  File('$dir/ratings_template.csv').writeAsStringSync(
    toCsv([
      ['item_id', 'scenario', 'situation', 'prompt', 'usefulness_1_5', 'notes'],
      ...rows,
    ]),
  );
  File('$dir/ratings_key.json').writeAsStringSync(
    '${const JsonEncoder.withIndent('  ').convert({'note': 'Do not show to raters.', 'items': key})}\n',
  );

  final folder = Directory('$dir/ratings');
  final scores = <String, List<num>>{};
  var raters = 0;
  if (folder.existsSync()) {
    for (final f in folder.listSync().whereType<File>()) {
      if (!f.path.endsWith('.csv')) continue;
      final table = parseCsv(f.readAsStringSync());
      if (table.length < 2) continue;
      raters++;
      final h = [for (final x in table.first) x.trim().toLowerCase()];
      final idCol = h.indexOf('item_id'), uCol = h.indexOf('usefulness_1_5');
      for (final r in table.skip(1)) {
        final u = num.tryParse(uCol < r.length ? r[uCol].trim() : '');
        if (u == null || u < 1 || u > 5) continue;
        for (final system in key[r[idCol].trim()] ?? const <String>[]) {
          (scores[system] ??= []).add(u);
        }
      }
    }
  }
  if (raters == 0) {
    return (
      json: null,
      row: '| Mean usefulness (1–5, blind) | not rated yet | not rated yet |',
    );
  }
  final e = MeanScore(scores['engine'] ?? []);
  final base = MeanScore(scores['baseline'] ?? []);
  String fmt(MeanScore m) => m.n == 0
      ? 'n/a'
      : '${m.mean.toStringAsFixed(2)} (n=${m.n}'
            '${m.n > 1 ? ', ±${m.halfWidth.toStringAsFixed(2)}' : ''})';
  return (
    json: {'raters': raters, 'engine': e.toJson(), 'baseline': base.toJson()},
    row:
        '| Mean usefulness (1–5, blind, $raters raters) | ${fmt(e)} | ${fmt(base)} |',
  );
}
