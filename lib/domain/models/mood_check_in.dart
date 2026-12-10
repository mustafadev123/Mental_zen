/// One mood check-in per local calendar day (document id = [localDate]).
class MoodCheckIn {
  const MoodCheckIn({
    required this.score,
    required this.localDate,
    required this.utcTimestamp,
    required this.timezone,
    this.tags = const [],
    this.note,
    this.syncPending = false,
  });

  /// 1 (very low) to 5 (great).
  final int score;
  final String localDate;

  /// When the check-in was last saved, in UTC.
  final DateTime utcTimestamp;

  /// IANA timezone the check-in was made in, e.g. America/New_York.
  final String timezone;
  final List<String> tags;

  /// Optional private note (≤ 280 characters), encrypted at rest. Never used
  /// by the reflective prompt engine.
  final String? note;
  final bool syncPending;

  MoodCheckIn copyWith({
    int? score,
    List<String>? tags,
    String? note,
    bool clearNote = false,
  }) => MoodCheckIn(
    score: score ?? this.score,
    localDate: localDate,
    utcTimestamp: utcTimestamp,
    timezone: timezone,
    tags: tags ?? this.tags,
    note: clearNote ? null : note ?? this.note,
    syncPending: syncPending,
  );
}
