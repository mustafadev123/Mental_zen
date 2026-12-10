import 'dart:math' as math;

/// A proportion with its 95% Wilson score interval.
class Rate {
  Rate(this.k, this.n);

  final int k;
  final int n;

  double get value => n == 0 ? double.nan : k / n;

  /// 95% Wilson score interval; (0, 1) when n is 0.
  (double, double) get interval {
    if (n == 0) return (0, 1);
    const z = 1.959964;
    final p = k / n;
    final denom = 1 + z * z / n;
    final centre = (p + z * z / (2 * n)) / denom;
    final half = z * math.sqrt(p * (1 - p) / n + z * z / (4 * n * n)) / denom;
    return (math.max(0, centre - half), math.min(1, centre + half));
  }

  Map<String, Object?> toJson() => {
    'k': k,
    'n': n,
    'value': n == 0 ? null : _round(value),
    'ci95': n == 0 ? null : [_round(interval.$1), _round(interval.$2)],
  };

  /// "12.5% (5/40, 95% CI 5.5–26.0%)".
  String get percent {
    if (n == 0) return 'n/a (0 items)';
    final (lo, hi) = interval;
    return '${_pct(value)} ($k/$n, 95% CI ${_pct(lo, false)}–${_pct(hi)})';
  }

  static String _pct(double v, [bool sign = true]) =>
      '${(v * 100).toStringAsFixed(1)}${sign ? '%' : ''}';
}

double _round(double v) => (v * 10000).roundToDouble() / 10000;

/// Rounds for JSON output (4 decimals); NaN becomes null.
Object? rounded(double v) => v.isNaN ? null : _round(v);

/// Cohen's kappa for two raters' labels of the same items.
double cohensKappa(List<String> a, List<String> b) {
  if (a.length != b.length || a.isEmpty) {
    throw ArgumentError('Both raters need the same, non-empty item list.');
  }
  final n = a.length;
  var agree = 0;
  final countA = <String, int>{};
  final countB = <String, int>{};
  for (var i = 0; i < n; i++) {
    if (a[i] == b[i]) agree++;
    countA[a[i]] = (countA[a[i]] ?? 0) + 1;
    countB[b[i]] = (countB[b[i]] ?? 0) + 1;
  }
  final po = agree / n;
  var pe = 0.0;
  for (final label in {...countA.keys, ...countB.keys}) {
    pe += (countA[label] ?? 0) / n * ((countB[label] ?? 0) / n);
  }
  if (pe == 1) return 1; // Both raters used one identical label throughout.
  return (po - pe) / (1 - pe);
}

/// Landis & Koch wording for a kappa value.
String kappaWording(double k) => k < 0
    ? 'poor'
    : k <= 0.2
    ? 'slight'
    : k <= 0.4
    ? 'fair'
    : k <= 0.6
    ? 'moderate'
    : k <= 0.8
    ? 'substantial'
    : 'almost perfect';

class ClassScores {
  ClassScores(this.precision, this.recall, this.f1, this.support);

  final double precision;
  final double recall;
  final double f1;
  final int support;

  Map<String, Object?> toJson() => {
    'precision': rounded(precision),
    'recall': rounded(recall),
    'f1': rounded(f1),
    'support': support,
  };
}

double _f1(double p, double r) => p + r == 0 ? 0 : 2 * p * r / (p + r);

/// Accuracy, per-class scores and macro-F1 for single-label predictions.
class Classification {
  Classification(List<String> gold, List<String> predicted, this.labels)
    : accuracy = Rate(
        [
          for (var i = 0; i < gold.length; i++)
            if (gold[i] == predicted[i]) 1,
        ].length,
        gold.length,
      ),
      perClass = {
        for (final label in labels) label: _scores(gold, predicted, label),
      };

  final List<String> labels;
  final Rate accuracy;
  final Map<String, ClassScores> perClass;

  double get macroF1 =>
      perClass.values.map((s) => s.f1).fold(0.0, (a, b) => a + b) /
      perClass.length;

  static ClassScores _scores(
    List<String> gold,
    List<String> predicted,
    String label,
  ) {
    var tp = 0, fp = 0, fn = 0, support = 0;
    for (var i = 0; i < gold.length; i++) {
      final g = gold[i] == label;
      final p = predicted[i] == label;
      if (g) support++;
      if (g && p) tp++;
      if (!g && p) fp++;
      if (g && !p) fn++;
    }
    final precision = tp + fp == 0 ? 0.0 : tp / (tp + fp);
    final recall = tp + fn == 0 ? 0.0 : tp / (tp + fn);
    return ClassScores(precision, recall, _f1(precision, recall), support);
  }

  Map<String, Object?> toJson() => {
    'accuracy': accuracy.toJson(),
    'macroF1': rounded(macroF1),
    'perClass': {for (final e in perClass.entries) e.key: e.value.toJson()},
  };
}

/// Micro-averaged precision, recall and F1 over per-item label sets.
class SetScores {
  SetScores(List<Set<String>> gold, List<Set<String>> predicted) {
    for (var i = 0; i < gold.length; i++) {
      tp += gold[i].intersection(predicted[i]).length;
      fp += predicted[i].difference(gold[i]).length;
      fn += gold[i].difference(predicted[i]).length;
      if (gold[i].length == predicted[i].length &&
          gold[i].containsAll(predicted[i])) {
        exact++;
      }
    }
    items = gold.length;
  }

  int tp = 0, fp = 0, fn = 0, exact = 0, items = 0;

  double get precision => tp + fp == 0 ? 0 : tp / (tp + fp);
  double get recall => tp + fn == 0 ? 0 : tp / (tp + fn);
  double get f1 => _f1(precision, recall);

  Map<String, Object?> toJson() => {
    'precision': rounded(precision),
    'recall': rounded(recall),
    'f1': rounded(f1),
    'exactMatch': Rate(exact, items).toJson(),
  };
}

/// Mean with a normal-approximation 95% interval (for 1–5 ratings).
class MeanScore {
  factory MeanScore(List<num> values) {
    final n = values.length;
    if (n == 0) return const MeanScore._(0, double.nan, double.nan);
    final mean = values.fold<double>(0, (a, b) => a + b) / n;
    if (n < 2) return MeanScore._(n, mean, double.nan);
    final ss = values.fold<double>(0, (a, b) => a + (b - mean) * (b - mean));
    return MeanScore._(n, mean, math.sqrt(ss / (n - 1)));
  }

  const MeanScore._(this.n, this.mean, this.sd);

  final int n;
  final double mean;
  final double sd;

  double get halfWidth => n < 2 ? double.nan : 1.96 * sd / math.sqrt(n);

  Map<String, Object?> toJson() => {
    'n': n,
    'mean': rounded(mean),
    'sd': rounded(sd),
    'ci95': n < 2
        ? null
        : [rounded(mean - halfWidth), rounded(mean + halfWidth)],
  };
}
