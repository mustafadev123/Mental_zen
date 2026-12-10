import 'dart:convert';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/data/repositories/firestore_account_repository.dart';
import 'package:mental_zen/domain/models/journal_entry.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/services/data_export.dart';

void main() {
  test('the export holds decrypted entries, check-ins and records', () {
    final export = DataExport.build(
      exportedAt: DateTime.utc(2026, 12, 10, 15),
      records: {
        'profile': {'timezone': 'America/New_York'},
      },
      checkIns: [
        MoodCheckIn(
          score: 4,
          localDate: '2026-12-09',
          utcTimestamp: DateTime.utc(2026, 12, 9, 14),
          timezone: 'America/New_York',
          tags: const ['friends'],
          note: 'Coffee with Sam',
        ),
        MoodCheckIn(
          score: 2,
          localDate: '2026-12-08',
          utcTimestamp: DateTime.utc(2026, 12, 8, 14),
          timezone: 'America/New_York',
        ),
      ],
      entries: const [
        JournalEntry(
          id: 'b',
          body: null,
          tags: [],
          localDate: '2026-12-09',
          version: 2,
        ),
        JournalEntry(
          id: 'a',
          body: 'Exam week',
          tags: ['exams'],
          localDate: '2026-12-09',
          version: 1,
          moodRef: '2026-12-09',
        ),
      ],
    );

    expect(export['format'], 'mental-zen-export');
    expect(export['exportedAt'], '2026-12-10T15:00:00.000Z');
    expect((export['profile']! as Map)['timezone'], 'America/New_York');
    final checkIns = export['checkIns']! as List;
    expect(
      [for (final c in checkIns) (c as Map)['localDate']],
      ['2026-12-08', '2026-12-09'],
    );
    expect((checkIns.last as Map)['note'], 'Coffee with Sam');
    expect((checkIns.first as Map).containsKey('note'), isFalse);
    final entries = export['journalEntries']! as List;
    expect((entries.first as Map)['body'], 'Exam week');
    expect((entries.last as Map)['unreadable'], isTrue);
    expect((entries.last as Map).containsKey('body'), isFalse);
    // Valid JSON, and the file name carries the local date.
    expect(jsonDecode(DataExport.encode(export)), isA<Map>());
    expect(
      DataExport.fileName(DateTime(2026, 12, 10, 9)),
      'mental-zen-export-2026-12-10.json',
    );
  });

  test('account records: JSON-safe, no device tokens, no key backup', () async {
    final db = FakeFirebaseFirestore();
    final user = db.collection('users').doc('alice');
    await user.set({
      'timezone': 'UTC',
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 1)),
    });
    await user.collection('settings').doc('reminders').set({
      'enabled': true,
      'tokens': ['secret-device-token'],
    });
    await user.collection('settings').doc('keyBackup').set({'salt': 's'});
    await user.collection('insights').doc('i1').set({
      'key': 'low_tag-exams',
      'feedback': 'helpful',
    });
    await user.collection('savedResources').doc('box-breathing').set({
      'savedAt': Timestamp.fromDate(DateTime.utc(2026, 12, 2)),
    });
    await user.collection('reminderLog').doc('l1').set({'action': 'sent'});

    final records = await FirestoreAccountRepository(
      db,
      _NoFunctions(),
      _NoAuth(),
      uid: 'alice',
    ).exportRecords();

    final json = jsonEncode(records);
    expect(json, isNot(contains('secret-device-token')));
    expect(json, isNot(contains('keyBackup')));
    expect(
      (records['profile']! as Map)['createdAt'],
      '2026-12-01T00:00:00.000Z',
    );
    expect((records['reminderSettings']! as Map)['enabled'], isTrue);
    expect((records['insights']! as List).single, {
      'id': 'i1',
      'key': 'low_tag-exams',
      'feedback': 'helpful',
    });
    expect(
      ((records['savedResources']! as List).single as Map)['savedAt'],
      '2026-12-02T00:00:00.000Z',
    );
    expect(records['reminderLog'], hasLength(1));
  });
}

class _NoFunctions implements FirebaseFunctions {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _NoAuth implements FirebaseAuth {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}
