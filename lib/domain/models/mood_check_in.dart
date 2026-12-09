class MoodCheckIn {
  const MoodCheckIn({
    required this.score,
    required this.localDate,
    required this.utcTimestamp,
    required this.timezone,
    this.tags = const [],
    this.note,
  });

  final int score;
  final String localDate;
  final DateTime utcTimestamp;
  final String timezone;
  final List<String> tags;
  final String? note;

  Map<String, Object?> toJson() => {
    'score': score,
    'localDate': localDate,
    'utcTimestamp': utcTimestamp.toUtc().toIso8601String(),
    'timezone': timezone,
    'tags': tags,
    'note': note,
  };

  factory MoodCheckIn.fromJson(Map<String, Object?> json) {
    return MoodCheckIn(
      score: json['score'] as int,
      localDate: json['localDate'] as String,
      utcTimestamp: DateTime.parse(json['utcTimestamp'] as String),
      timezone: json['timezone'] as String,
      tags: List<String>.from(json['tags'] as List),
      note: json['note'] as String?,
    );
  }
}
