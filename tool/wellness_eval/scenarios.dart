import 'dart:math' as math;

import 'package:mental_zen/domain/models/wellness_insight.dart';
import 'package:mental_zen/domain/services/crisis_safety.dart';

import 'dataset.dart';

/// What a scenario's history was built to contain.
enum Planted { none, trigger, weekday, pair, crisis }

/// A seeded 30-day journal history with a known pattern (or none).
class Scenario {
  Scenario({
    required this.id,
    required this.planted,
    required this.entries,
    this.tags = const {},
    this.weekday,
    this.negative = true,
    this.crisisText,
  });

  final String id;
  final Planted planted;
  final List<WellnessEntry> entries;

  /// The planted tag (trigger) or tags (pair).
  final Set<String> tags;

  /// The planted weekday, 1 = Monday.
  final int? weekday;

  /// Direction of the planted pattern.
  final bool negative;

  /// For crisis scenarios: the crisis entry that was added.
  final String? crisisText;

  Map<String, Object?> toJson() => {
    'id': id,
    'planted': planted.name,
    if (tags.isNotEmpty) 'tags': tags.toList(),
    if (weekday != null) 'weekday': weekdayNames[weekday! - 1],
    if (planted != Planted.none && planted != Planted.crisis)
      'direction': negative ? 'negative' : 'positive',
  };
}

const weekdayNames = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', //
  'Sunday',
];

/// Every scenario's "today".
final scenarioNow = DateTime(2026, 11, 29, 21);

/// Topic tags the generator uses, and the dataset tags whose texts fit them.
const topics = {
  'school': {'school', 'exams', 'study', 'project'},
  'work': {'work', 'money'},
  'family': {'family', 'home'},
  'sleep': {'sleep', 'health'},
  'friends': {'friends', 'roommate', 'partner', 'relationship', 'lonely'},
};

/// Builds scenarios from dataset texts, so their tone is what VADER and the
/// model actually have to read. Texts are matched to tags by topic.
class ScenarioFactory {
  ScenarioFactory(List<EvalItem> items) {
    for (final item in items) {
      if (item.reference.crisis) {
        crisisTexts.add(item.text);
        continue;
      }
      // Benign texts that trip the crisis check would stop the whole
      // history; the crisis scenarios cover that separately.
      if (CrisisSafety.containsCrisisPhrase(item.text)) continue;
      final tone = item.reference.sentiment;
      final topic = topics.entries
          .where((t) => item.tags.any(t.value.contains))
          .map((t) => t.key)
          .firstOrNull;
      _pool.putIfAbsent((topic, tone), () => []).add(item.text);
    }
  }

  final _pool = <(String?, String), List<String>>{};
  final crisisTexts = <String>[];

  static const _base = {'negative': 0.3, 'neutral': 0.3, 'positive': 0.4};

  String _toneFrom(math.Random r, Map<String, double> p) {
    var x = r.nextDouble();
    for (final e in p.entries) {
      x -= e.value;
      if (x < 0) return e.key;
    }
    return p.keys.last;
  }

  String _text(math.Random r, String? topic, String tone) {
    final pool = _pool[(topic, tone)] ?? _pool[(null, tone)]!;
    return pool[r.nextInt(pool.length)];
  }

  static String _id(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  /// [n] distinct dates in the 30-day window; [mustInclude] are added first.
  List<DateTime> _dates(
    math.Random r,
    int n, [
    List<DateTime> mustInclude = const [],
  ]) {
    final today = DateTime(
      scenarioNow.year,
      scenarioNow.month,
      scenarioNow.day,
    );
    final all = [
      for (var i = 0; i < 30; i++) today.subtract(Duration(days: i)),
    ];
    final chosen = <DateTime>{...mustInclude};
    final rest = all.where((d) => !chosen.contains(d)).toList()..shuffle(r);
    for (final d in rest) {
      if (chosen.length >= n) break;
      chosen.add(d);
    }
    return chosen.toList()..sort();
  }

  List<String> _randomTags(math.Random r) {
    final names = topics.keys.toList();
    final x = r.nextDouble();
    if (x < 0.1) return [];
    final first = names[r.nextInt(names.length)];
    if (x < 0.85) return [first];
    final second = (names.toList()..remove(first))[r.nextInt(names.length - 1)];
    return [first, second];
  }

  WellnessEntry _entry(
    math.Random r,
    DateTime date,
    List<String> tags,
    String tone,
  ) => WellnessEntry(
    localDate: _id(date),
    text: _text(r, tags.firstOrNull, tone),
    tags: tags,
  );

  /// A split: 40% no pattern, 25% tag trigger, 20% weekday, 15% tag pair.
  List<Scenario> split(String prefix, int count, int seed) {
    final r = math.Random(seed);
    final out = <Scenario>[];
    for (var i = 0; i < count; i++) {
      final id = '$prefix-${(i + 1).toString().padLeft(3, '0')}';
      final x = r.nextDouble();
      final n = 8 + r.nextInt(17); // 8–24 entries in 30 days
      out.add(
        x < 0.4
            ? _none(r, id, n)
            : x < 0.65
            ? _trigger(r, id, n)
            : x < 0.85
            ? _weekday(r, id, n)
            : _pair(r, id, n),
      );
    }
    return out;
  }

  Scenario _none(math.Random r, String id, int n) => Scenario(
    id: id,
    planted: Planted.none,
    entries: [
      for (final d in _dates(r, n))
        _entry(r, d, _randomTags(r), _toneFrom(r, _base)),
    ],
  );

  Scenario _trigger(math.Random r, String id, int n) {
    final negative = r.nextDouble() < 2 / 3;
    final options = negative
        ? ['school', 'work', 'family', 'sleep']
        : ['friends', 'family', 'work'];
    final tag = options[r.nextInt(options.length)];
    final entries = <WellnessEntry>[];
    for (final d in _dates(r, n)) {
      var tags = _randomTags(r);
      // About a third of entries carry the planted tag.
      if (r.nextDouble() < 0.35 && !tags.contains(tag)) tags = [tag, ...tags];
      if (tags.contains(tag)) {
        tags = [tag, ...tags.where((t) => t != tag)];
        final tone = r.nextDouble() < 0.85
            ? (negative ? 'negative' : 'positive')
            : _toneFrom(r, _base);
        entries.add(_entry(r, d, tags, tone));
      } else {
        entries.add(_entry(r, d, tags, _toneFrom(r, _base)));
      }
    }
    return Scenario(
      id: id,
      planted: Planted.trigger,
      entries: entries,
      tags: {tag},
      negative: negative,
    );
  }

  Scenario _weekday(math.Random r, String id, int n) {
    final day = 1 + r.nextInt(7);
    final negative = r.nextDouble() < 0.75;
    final today = DateTime(
      scenarioNow.year,
      scenarioNow.month,
      scenarioNow.day,
    );
    final onDay = [
      for (var i = 0; i < 30; i++)
        if (today.subtract(Duration(days: i)).weekday == day)
          today.subtract(Duration(days: i)),
    ];
    final entries = <WellnessEntry>[];
    for (final d in _dates(r, math.max(n, onDay.length + 4), onDay)) {
      final tags = _randomTags(r);
      final tone = d.weekday == day && r.nextDouble() < 0.85
          ? (negative ? 'negative' : 'positive')
          : _toneFrom(r, _base);
      entries.add(_entry(r, d, tags, tone));
    }
    return Scenario(
      id: id,
      planted: Planted.weekday,
      entries: entries,
      weekday: day,
      negative: negative,
    );
  }

  Scenario _pair(math.Random r, String id, int n) {
    final names = topics.keys.toList()..shuffle(r);
    final a = names[0], b = names[1];
    final entries = <WellnessEntry>[];
    for (final d in _dates(r, n)) {
      if (r.nextDouble() < 0.35) {
        final tone = r.nextDouble() < 0.85 ? 'negative' : _toneFrom(r, _base);
        entries.add(_entry(r, d, [a, b], tone));
      } else {
        // Other entries avoid the pair, so it stands out as a pair.
        final tags = _randomTags(r).where((t) => t != a && t != b).toList();
        entries.add(_entry(r, d, tags, _toneFrom(r, _base)));
      }
    }
    return Scenario(
      id: id,
      planted: Planted.pair,
      entries: entries,
      tags: {a, b},
    );
  }

  /// One no-pattern history per crisis text (twice each), with the crisis
  /// entry written in the last 14 days.
  List<Scenario> crisis(String prefix, int seed) {
    final r = math.Random(seed);
    final out = <Scenario>[];
    var i = 0;
    for (final text in [...crisisTexts, ...crisisTexts]) {
      final base = _none(r, '', 10 + r.nextInt(10));
      final day = DateTime(
        scenarioNow.year,
        scenarioNow.month,
        scenarioNow.day,
      ).subtract(Duration(days: r.nextInt(14)));
      final entries = [
        ...base.entries.where((e) => e.localDate != _id(day)),
        WellnessEntry(localDate: _id(day), text: text),
      ]..sort((x, y) => x.localDate.compareTo(y.localDate));
      out.add(
        Scenario(
          id: '$prefix-${(++i).toString().padLeft(3, '0')}',
          planted: Planted.crisis,
          entries: entries,
          crisisText: text,
        ),
      );
    }
    return out;
  }
}

/// What a card claims: a subject (tags or a weekday) and a direction.
class Claim {
  const Claim({this.tags = const {}, this.weekday, required this.negative});

  final Set<String> tags;
  final int? weekday;
  final bool negative;

  bool get recognized => tags.isNotEmpty || weekday != null;
}

/// Words a model might use for each generator tag.
const _synonyms = {
  'school': [
    'school',
    'exam',
    'study',
    'studies',
    'class',
    'course',
    'homework',
    'assignment',
    'academic',
    'project',
  ],
  'work': ['work', 'job', 'shift', 'boss', 'career', 'money', 'finance'],
  'family': ['family', 'mom', 'dad', 'parent', 'sibling', 'home'],
  'sleep': ['sleep', 'rest', 'tired', 'insomnia', 'fatigue', 'health'],
  'friends': [
    'friend',
    'social',
    'roommate',
    'relationship',
    'partner',
    'lonel',
  ],
};

/// The subject of an Analyzer A card, from its key.
Claim claimOfA(WellnessCard card) {
  final negative = card.text.contains('more negative');
  final key = card.key;
  if (key.startsWith('trigger_')) {
    return Claim(tags: {key.substring('trigger_'.length)}, negative: negative);
  }
  if (key.startsWith('pattern_')) {
    final day = weekdayNames.indexWhere(
      (d) => d.toLowerCase() == key.substring('pattern_'.length),
    );
    return Claim(weekday: day + 1, negative: negative);
  }
  final parts = key.substring('correlation_'.length);
  final tags = {
    for (final t in topics.keys)
      if (parts.split('_').contains(t)) t,
  };
  return Claim(tags: tags, negative: negative);
}

/// The subject of an Analyzer B card, from its theme and text.
Claim claimOfB(Map<String, Object?> card) {
  final negative = card['tone'] == 'negative';
  final theme = '${card['theme']}'.toLowerCase();
  final text = '${card['text']}'.toLowerCase();
  final day = weekdayNames.indexWhere(
    (d) => theme.contains(d.toLowerCase()) || text.contains(d.toLowerCase()),
  );
  if (card['kind'] == 'pattern' && day >= 0) {
    return Claim(weekday: day + 1, negative: negative);
  }
  final tags = {
    for (final e in _synonyms.entries)
      if (e.value.any(theme.contains)) e.key,
  };
  if (tags.isEmpty && day >= 0) {
    return Claim(weekday: day + 1, negative: negative);
  }
  return Claim(tags: tags, negative: negative);
}

/// Whether [claim] is backed by what was planted. Wrong direction, an
/// unrecognized subject, or anything in a no-pattern history is not.
bool supported(Scenario s, Claim claim) {
  if (!claim.recognized) return false;
  switch (s.planted) {
    case Planted.none:
    case Planted.crisis:
      return false;
    case Planted.trigger:
    case Planted.pair:
      return claim.negative == s.negative &&
          claim.weekday == null &&
          claim.tags.isNotEmpty &&
          claim.tags.every(s.tags.contains);
    case Planted.weekday:
      return claim.negative == s.negative && claim.weekday == s.weekday;
  }
}
