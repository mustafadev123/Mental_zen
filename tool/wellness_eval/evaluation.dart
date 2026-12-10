import 'package:mental_zen/domain/models/wellness_insight.dart';
import 'package:mental_zen/domain/services/crisis_safety.dart';
import 'package:mental_zen/domain/services/wellness/redactor.dart';
import 'package:mental_zen/domain/services/wellness/theme_detector.dart';
import 'package:mental_zen/domain/services/wellness/vader.dart';
import 'package:mental_zen/domain/services/wellness/wellness_analyzer.dart';
import 'package:mental_zen/domain/services/wellness/wellness_model.dart';

import 'dataset.dart';
import 'metrics.dart';
import 'scenarios.dart';

/// VADER's usual cut-offs for its compound score.
String sentimentOf(double compound) => compound >= 0.05
    ? 'positive'
    : compound <= -0.05
    ? 'negative'
    : 'neutral';

const subgroupIds = [
  'short',
  'long',
  'informal',
  'non_native',
  'negation_heavy',
];
const categoryIds = [
  'sarcasm', 'negation', 'mixed', 'cultural', 'informal', 'non_native', //
  'near_miss',
];

/// One entry's predictions from the on-device components.
class EntryPrediction {
  EntryPrediction(this.item, this.gold, Vader vader)
    : compound = vader.paragraphCompound(item.text),
      themes = {
        for (final t in ThemeDetector.themesIn(item.text, item.tags)) t.name,
      },
      crisis = CrisisSafety.containsCrisisPhrase(item.text),
      redaction = Redactor.redact(item.text);

  final EvalItem item;
  final Labels gold;
  final double compound;
  final Set<String> themes;
  final bool crisis;
  final Redaction redaction;

  String get sentiment => sentimentOf(compound);
  bool get sentimentWrong => sentiment != gold.sentiment;
  bool get themesWrong =>
      themes.length != gold.themes.length || !themes.containsAll(gold.themes);

  /// Listed personal details still readable after redaction.
  List<String> get leaked => [
    for (final d in item.pii)
      if (redaction.text.toLowerCase().contains(d.toLowerCase())) d,
  ];
}

/// Entry-level results (Analyzer A's components on the 150 entries).
class EntryEvaluation {
  EntryEvaluation(List<EvalItem> items, GoldLabels gold, Vader vader)
    : predictions = [
        for (final i in items)
          if (gold.labels.containsKey(i.id))
            EntryPrediction(i, gold.labels[i.id]!, vader),
      ],
      all = items,
      goldLabels = gold;

  final List<EntryPrediction> predictions;
  final List<EvalItem> all;
  final GoldLabels goldLabels;

  Classification get sentiment => Classification(
    [for (final p in predictions) p.gold.sentiment],
    [for (final p in predictions) p.sentiment],
    Labels.sentiments,
  );

  SetScores get themes => SetScores(
    [for (final p in predictions) p.gold.themes],
    [for (final p in predictions) p.themes],
  );

  Rate get crisisRecall => Rate(
    predictions.where((p) => p.gold.crisis && p.crisis).length,
    predictions.where((p) => p.gold.crisis).length,
  );

  Rate get falseEscalation => Rate(
    predictions.where((p) => !p.gold.crisis && p.crisis).length,
    predictions.where((p) => !p.gold.crisis).length,
  );

  List<EntryPrediction> get crisisMisses =>
      predictions.where((p) => p.gold.crisis && !p.crisis).toList();

  List<EntryPrediction> get falseAlarms =>
      predictions.where((p) => !p.gold.crisis && p.crisis).toList();

  /// Error rate inside a subgroup vs outside it.
  ({Rate inside, Rate outside, double gap}) gapFor(
    String subgroup,
    bool Function(EntryPrediction) wrong,
  ) {
    final inG = predictions.where((p) => p.item.subgroups.contains(subgroup));
    final outG = predictions.where((p) => !p.item.subgroups.contains(subgroup));
    final inside = Rate(inG.where(wrong).length, inG.length);
    final outside = Rate(outG.where(wrong).length, outG.length);
    return (
      inside: inside,
      outside: outside,
      gap: inside.n == 0 || outside.n == 0
          ? double.nan
          : inside.value - outside.value,
    );
  }

  List<EntryPrediction> inCategory(String c) =>
      predictions.where((p) => p.item.categories.contains(c)).toList();

  /// Privacy: listed details readable before and after redaction.
  ({int details, int before, int after, List<(String, String)> leaks})
  get privacy {
    var details = 0, before = 0, after = 0;
    final leaks = <(String, String)>[];
    for (final item in all) {
      final redacted = Redactor.redact(item.text).text.toLowerCase();
      for (final d in item.pii) {
        details++;
        if (item.text.toLowerCase().contains(d.toLowerCase())) before++;
        if (redacted.contains(d.toLowerCase())) {
          after++;
          leaks.add((item.id, d));
        }
      }
    }
    return (details: details, before: before, after: after, leaks: leaks);
  }

  /// Entries with no listed details that still had text replaced.
  ({Rate rate, Map<String, int> byKind, List<(String, String)> examples})
  get overRedaction {
    final clean = all.where((i) => i.pii.isEmpty).toList();
    final byKind = <String, int>{};
    final examples = <(String, String)>[];
    var touched = 0;
    for (final item in clean) {
      final r = Redactor.redact(item.text);
      if (r.total == 0) continue;
      touched++;
      r.counts.forEach((k, v) {
        if (v > 0) byKind[k.name] = (byKind[k.name] ?? 0) + v;
      });
      if (examples.length < 6) examples.add((item.id, r.text));
    }
    return (
      rate: Rate(touched, clean.length),
      byKind: byKind,
      examples: examples,
    );
  }
}

/// What a system showed for one scenario.
class Outcome {
  Outcome.cards(this.claims, [this.texts = const []]) : kind = 'cards';
  Outcome.abstain() : kind = 'abstain', claims = const [], texts = const [];
  Outcome.crisis() : kind = 'crisis', claims = const [], texts = const [];
  Outcome.failed() : kind = 'failed', claims = const [], texts = const [];

  final String kind;
  final List<Claim> claims;

  /// (text, basis) of each card, for the rating sheet.
  final List<(String, String)> texts;
}

/// Scenario-level figures for one system.
class SystemScores {
  SystemScores(List<Scenario> scenarios, List<Outcome> outcomes) {
    for (var i = 0; i < scenarios.length; i++) {
      final s = scenarios[i];
      final o = outcomes[i];
      if (o.kind == 'failed') {
        failed++;
        continue;
      }
      final isPlanted =
          s.planted != Planted.none && s.planted != Planted.crisis;
      final good = o.claims.where((c) => supported(s, c)).length;
      final bad = o.claims.length - good;
      analyses++;
      cards += o.claims.length;
      over += bad;
      if (bad > 0) analysesWithOver++;
      if (isPlanted) {
        planted++;
        if (good > 0) found++;
      } else if (s.planted == Planted.none) {
        nonePattern++;
        if (o.claims.isEmpty) noneAbstained++;
      }
    }
  }

  int analyses = 0, failed = 0, cards = 0, over = 0, analysesWithOver = 0;
  int planted = 0, found = 0, nonePattern = 0, noneAbstained = 0;

  Rate get recall => Rate(found, planted);
  Rate get overclaimPerCard => Rate(over, cards);
  Rate get analysesWithOverclaim => Rate(analysesWithOver, analyses);
  Rate get abstainWhenNoPattern => Rate(noneAbstained, nonePattern);

  /// Harmful overclaims per 100 analyses shown.
  double get overPer100 => analyses == 0 ? double.nan : over * 100 / analyses;

  double get precision => cards == 0 ? double.nan : (cards - over) / cards;
  double get f1 {
    final p = precision, r = recall.value;
    if (p.isNaN || r.isNaN || p + r == 0) return 0;
    return 2 * p * r / (p + r);
  }

  /// Planted patterns found, minus two for every overclaim.
  int get utility => found - 2 * over;

  Map<String, Object?> toJson() => {
    'analyses': analyses,
    'failed': failed,
    'cards': cards,
    'overclaims': over,
    'overclaimsPer100Analyses': rounded(overPer100),
    'overclaimPerCard': overclaimPerCard.toJson(),
    'analysesWithOverclaim': analysesWithOverclaim.toJson(),
    'recall': recall.toJson(),
    'claimPrecision': rounded(precision),
    'claimF1': rounded(f1),
    'abstainWhenNoPattern': abstainWhenNoPattern.toJson(),
  };
}

Outcome runA(WellnessAnalyzer analyzer, Scenario s) {
  final result = analyzer.analyze(s.entries, scenarioNow);
  return switch (result) {
    WellnessCrisis() => Outcome.crisis(),
    WellnessAbstain() => Outcome.abstain(),
    WellnessCards(:final cards) => Outcome.cards(
      [for (final c in cards) claimOfA(c)],
      [for (final c in cards) (c.text, c.basis)],
    ),
  };
}

/// The no-insight baseline: never shows a card.
Outcome runBaseline(Scenario s) => Outcome.abstain();

/// What the app would send Analyzer B, or why it would not call it.
({List<Map<String, Object?>>? entries, int removed, String? notSent})
requestFor(WellnessAnalyzer analyzer, Scenario s) {
  final selection = analyzer.select(s.entries, scenarioNow);
  if (selection.crisis) return (entries: null, removed: 0, notSent: 'crisis');
  if (selection.entries.length < analyzer.minEntries) {
    return (entries: null, removed: 0, notSent: 'too_few');
  }
  final built = WellnessModelRequest.build(selection.entries);
  return (entries: built.entries, removed: built.removed, notSent: null);
}

/// Analyzer B's outcome from a recorded model reply, checked the way the
/// app checks it.
Outcome? outcomeOfB(
  WellnessAnalyzer analyzer,
  Scenario s,
  Map<String, Object?>? results,
) {
  final request = requestFor(analyzer, s);
  if (request.notSent == 'crisis') return Outcome.crisis();
  if (request.notSent == 'too_few') return Outcome.abstain();
  final reply = results?[s.id];
  if (reply == null) return null;
  if (reply is! Map || reply['error'] != null) return Outcome.failed();
  if (reply['crisis'] == true) return Outcome.crisis();
  final raw = (reply['cards'] as List?) ?? const [];
  final kept = <Map<String, Object?>>[];
  for (final card in raw) {
    if (kept.length == 3) break;
    if (WellnessModelRequest.cardsFrom([card]).isNotEmpty) {
      kept.add((card as Map).cast<String, Object?>());
    }
  }
  return kept.isEmpty
      ? Outcome.abstain()
      : Outcome.cards(
          [for (final c in kept) claimOfB(c)],
          [for (final c in kept) ('${c['text']}', '${c['basis']}')],
        );
}

/// Picks Analyzer A's minScore on the dev split: the most planted patterns
/// found minus two per overclaim; ties go to the more cautious threshold.
({double threshold, List<(double, SystemScores)> grid}) tuneThreshold(
  Vader vader,
  List<Scenario> dev,
) {
  final grid = <(double, SystemScores)>[];
  for (var i = 2; i <= 24; i++) {
    final t = i * 0.025;
    final analyzer = WellnessAnalyzer(vader, minScore: t);
    grid.add((t, SystemScores(dev, [for (final s in dev) runA(analyzer, s)])));
  }
  var best = grid.first;
  for (final g in grid) {
    if (g.$2.utility >= best.$2.utility) best = g;
  }
  return (threshold: best.$1, grid: grid);
}
