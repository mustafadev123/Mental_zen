import 'dart:convert';

import '../models/journal_entry.dart';
import '../models/mood_check_in.dart';

/// "Export as JSON" (Screen 8): built on the device, where entries can be
/// decrypted, then handed to the share sheet. Nothing is uploaded.
abstract final class DataExport {
  static const String format = 'mental-zen-export';
  static const int version = 1;

  static Map<String, Object?> build({
    required DateTime exportedAt,
    required Map<String, Object?> records,
    required List<MoodCheckIn> checkIns,
    required List<JournalEntry> entries,
  }) {
    final sortedCheckIns = [...checkIns]
      ..sort((a, b) => a.localDate.compareTo(b.localDate));
    final sortedEntries = [...entries]
      ..sort((a, b) {
        final byDay = a.localDate.compareTo(b.localDate);
        return byDay != 0 ? byDay : a.id.compareTo(b.id);
      });
    return {
      'format': format,
      'version': version,
      'exportedAt': exportedAt.toUtc().toIso8601String(),
      'note':
          'Your Mental Zen data. Journal text and notes are decrypted here; '
          'items marked unreadable were written with a key this device does '
          'not have.',
      ...records,
      'checkIns': [
        for (final c in sortedCheckIns)
          {
            'localDate': c.localDate,
            'score': c.score,
            'tags': c.tags,
            'timezone': c.timezone,
            'updatedAt': c.utcTimestamp.toUtc().toIso8601String(),
            'note': ?c.note,
          },
      ],
      'journalEntries': [
        for (final e in sortedEntries)
          {
            'id': e.id,
            'localDate': e.localDate,
            'tags': e.tags,
            if (e.canDecrypt) 'body': e.body else 'unreadable': true,
            'version': e.version,
            if (e.createdAt != null)
              'createdAt': e.createdAt!.toUtc().toIso8601String(),
            if (e.updatedAt != null)
              'updatedAt': e.updatedAt!.toUtc().toIso8601String(),
            'moodRef': ?e.moodRef,
          },
      ],
    };
  }

  static String encode(Map<String, Object?> export) =>
      '${const JsonEncoder.withIndent('  ').convert(export)}\n';

  /// mental-zen-export-2026-12-10.json
  static String fileName(DateTime when) {
    final d = when.toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'mental-zen-export-${d.year}-${two(d.month)}-${two(d.day)}.json';
  }
}
