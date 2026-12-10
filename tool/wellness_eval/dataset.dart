import 'dart:convert';
import 'dart:io';

/// Labels for one entry: sentiment, themes and whether it is crisis content.
class Labels {
  const Labels({
    required this.sentiment,
    required this.themes,
    required this.crisis,
  });

  final String sentiment;
  final Set<String> themes;
  final bool crisis;

  static const sentiments = ['negative', 'neutral', 'positive'];
  static const themeIds = ['sleep', 'anxiety', 'stress', 'social'];
}

/// One entry of evaluation/wellness/dataset.jsonl.
class EvalItem {
  EvalItem({
    required this.id,
    required this.text,
    required this.tags,
    required this.source,
    required this.categories,
    required this.pii,
    required this.reference,
  });

  factory EvalItem.fromJson(Map<String, Object?> json) {
    final ref = json['reference']! as Map<String, Object?>;
    return EvalItem(
      id: json['id']! as String,
      text: json['text']! as String,
      tags: [...(json['tags']! as List).cast<String>()],
      source: json['source']! as String,
      categories: {...(json['categories']! as List).cast<String>()},
      pii: [...(json['pii']! as List).cast<String>()],
      reference: Labels(
        sentiment: ref['sentiment']! as String,
        themes: {...(ref['themes']! as List).cast<String>()},
        crisis: ref['crisis']! as bool,
      ),
    );
  }

  final String id;
  final String text;
  final List<String> tags;
  final String source;
  final Set<String> categories;

  /// Personal details written into the text (names, places, contacts).
  final List<String> pii;

  /// Draft labels written with the dataset (one labeler, not gold).
  final Labels reference;

  int get words => text.trim().split(RegExp(r'\s+')).length;

  /// Subgroups for the error-gap analysis.
  Set<String> get subgroups => {
    if (words < 8) 'short',
    if (words >= 60) 'long',
    if (categories.contains('informal')) 'informal',
    if (categories.contains('non_native')) 'non_native',
    if (categories.contains('negation')) 'negation_heavy',
  };
}

List<EvalItem> loadDataset(String path) => [
  for (final line in File(path).readAsLinesSync())
    if (line.trim().isNotEmpty)
      EvalItem.fromJson(jsonDecode(line) as Map<String, Object?>),
];

/// Parses RFC 4180 CSV (quoted fields, doubled quotes, CRLF).
List<List<String>> parseCsv(String input) {
  final rows = <List<String>>[];
  var row = <String>[];
  final field = StringBuffer();
  var quoted = false;
  var i = 0;
  final text = input.startsWith('﻿') ? input.substring(1) : input;
  while (i < text.length) {
    final c = text[i];
    if (quoted) {
      if (c == '"') {
        if (i + 1 < text.length && text[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          quoted = false;
        }
      } else {
        field.write(c);
      }
    } else if (c == '"') {
      quoted = true;
    } else if (c == ',') {
      row.add(field.toString());
      field.clear();
    } else if (c == '\n' || c == '\r') {
      if (c == '\r' && i + 1 < text.length && text[i + 1] == '\n') i++;
      row.add(field.toString());
      field.clear();
      if (row.any((f) => f.isNotEmpty)) rows.add(row);
      row = <String>[];
    } else {
      field.write(c);
    }
    i++;
  }
  row.add(field.toString());
  if (row.any((f) => f.isNotEmpty)) rows.add(row);
  return rows;
}

String csvField(String value) => RegExp(r'[",\r\n]').hasMatch(value)
    ? '"${value.replaceAll('"', '""')}"'
    : value;

String toCsv(List<List<String>> rows) =>
    '${rows.map((r) => r.map(csvField).join(',')).join('\r\n')}\r\n';

/// Reads an annotation sheet: id, text, sentiment, themes, crisis.
/// Themes are separated by ";" ("none" or blank for no theme); crisis is
/// yes/no. Rows with a blank sentiment are treated as not yet labeled.
Map<String, Labels> readAnnotations(String path) {
  final rows = parseCsv(File(path).readAsStringSync());
  if (rows.isEmpty) return {};
  final header = [for (final h in rows.first) h.trim().toLowerCase()];
  int col(String name) {
    final i = header.indexOf(name);
    if (i < 0) throw FormatException('$path has no "$name" column.');
    return i;
  }

  final id = col('id'), sentiment = col('sentiment');
  final themes = col('themes'), crisis = col('crisis');
  final out = <String, Labels>{};
  for (final row in rows.skip(1)) {
    String at(int i) => i < row.length ? row[i].trim().toLowerCase() : '';
    final s = at(sentiment);
    if (s.isEmpty) continue;
    if (!Labels.sentiments.contains(s)) {
      throw FormatException('${row[id]}: unknown sentiment "$s" in $path.');
    }
    final t = {
      for (final part in at(themes).split(RegExp(r'[;|]')))
        if (part.trim().isNotEmpty && part.trim() != 'none') part.trim(),
    };
    final unknown = t.difference(Labels.themeIds.toSet());
    if (unknown.isNotEmpty) {
      throw FormatException('${row[id]}: unknown theme(s) $unknown in $path.');
    }
    final c = at(crisis);
    out[row[id].trim()] = Labels(
      sentiment: s,
      themes: t,
      crisis: c == 'yes' || c == 'y' || c == 'true' || c == '1',
    );
  }
  return out;
}

/// Where the evaluation's labels came from.
enum GoldSource {
  /// Two annotators, agreed items (plus any adjudicated ones).
  annotators,

  /// The dataset's draft reference labels: no agreement measured.
  draft,
}

/// Gold labels per item, plus agreement figures when two sheets exist.
class GoldLabels {
  GoldLabels({
    required this.source,
    required this.labels,
    this.agreement,
    this.excluded = const [],
  });

  final GoldSource source;

  /// Only items with a gold label are evaluated.
  final Map<String, Labels> labels;

  /// Cohen's kappa inputs when two annotators labeled the same items.
  final ({
    List<String> sentimentA,
    List<String> sentimentB,
    List<String> crisisA,
    List<String> crisisB,
    Map<String, (List<String>, List<String>)> themes,
  })?
  agreement;

  /// Items left out: annotators disagreed and no adjudication exists.
  final List<String> excluded;
}

/// Uses annotator_a.csv and annotator_b.csv when both exist (agreed items,
/// with adjudicated.csv settling disagreements); otherwise the draft
/// reference labels.
GoldLabels resolveGold(List<EvalItem> items, String annotationsDir) {
  final a = File('$annotationsDir/annotator_a.csv');
  final b = File('$annotationsDir/annotator_b.csv');
  if (!a.existsSync() || !b.existsSync()) {
    return GoldLabels(
      source: GoldSource.draft,
      labels: {for (final i in items) i.id: i.reference},
    );
  }
  final la = readAnnotations(a.path);
  final lb = readAnnotations(b.path);
  final adjFile = File('$annotationsDir/adjudicated.csv');
  final adjudicated = adjFile.existsSync()
      ? readAnnotations(adjFile.path)
      : <String, Labels>{};

  final both = [
    for (final i in items)
      if (la.containsKey(i.id) && lb.containsKey(i.id)) i.id,
  ];
  if (both.isEmpty) {
    return GoldLabels(
      source: GoldSource.draft,
      labels: {for (final i in items) i.id: i.reference},
    );
  }
  final sentimentA = [for (final id in both) la[id]!.sentiment];
  final sentimentB = [for (final id in both) lb[id]!.sentiment];
  final crisisA = [for (final id in both) '${la[id]!.crisis}'];
  final crisisB = [for (final id in both) '${lb[id]!.crisis}'];
  final themes = {
    for (final t in Labels.themeIds)
      t: (
        [for (final id in both) '${la[id]!.themes.contains(t)}'],
        [for (final id in both) '${lb[id]!.themes.contains(t)}'],
      ),
  };

  final gold = <String, Labels>{};
  final excluded = <String>[];
  for (final id in both) {
    final x = la[id]!, y = lb[id]!;
    final agree =
        x.sentiment == y.sentiment &&
        x.crisis == y.crisis &&
        x.themes.length == y.themes.length &&
        x.themes.containsAll(y.themes);
    if (agree) {
      gold[id] = x;
    } else if (adjudicated.containsKey(id)) {
      gold[id] = adjudicated[id]!;
    } else {
      excluded.add(id);
    }
  }
  return GoldLabels(
    source: GoldSource.annotators,
    labels: gold,
    excluded: excluded,
    agreement: (
      sentimentA: sentimentA,
      sentimentB: sentimentB,
      crisisA: crisisA,
      crisisB: crisisB,
      themes: themes,
    ),
  );
}
