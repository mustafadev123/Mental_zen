import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/data/repositories/firestore_reminder_repository.dart';
import 'package:mental_zen/domain/models/reminder_settings.dart';

import '../support/fakes.dart';

void main() {
  late FakeFirebaseFirestore db;
  late FirestoreReminderRepository repository;
  const path = 'users/alice/settings/reminders';

  setUp(() {
    db = FakeFirebaseFirestore();
    repository = FirestoreReminderRepository(
      db,
      const FixedTimezone('Europe/Berlin'),
      uid: 'alice',
    );
  });

  final settings = ReminderSettings.defaults(timezone: '', enabled: true);

  test('saves the full schema with the device timezone', () async {
    await repository.save(settings);
    final data = (await db.doc(path).get()).data()!;
    expect(data, containsPair('timezone', 'Europe/Berlin'));
    expect(data, containsPair('times', ['20:00']));
    expect(data, containsPair('days', [1, 2, 3, 4, 5, 6, 7]));
    expect(data, containsPair('quietStart', '22:00'));
    expect(data, containsPair('dailyCap', 1));
    expect(data['updatedAt'], isA<Timestamp>());
    expect(data.containsKey('tokens'), isFalse);

    final watched = await repository.watchSettings().first;
    expect(watched?.enabled, isTrue);
    expect(watched?.timezone, 'Europe/Berlin');
  });

  test('saving keeps registered devices; at most 5 are kept', () async {
    var current = settings;
    for (var i = 1; i <= 6; i++) {
      await repository.addToken(current, 't$i');
      current = (await repository.watchSettings().first)!;
    }
    expect(current.tokens, ['t2', 't3', 't4', 't5', 't6']);

    await repository.addToken(current, 't4');
    current = (await repository.watchSettings().first)!;
    expect(current.tokens, ['t2', 't3', 't5', 't6', 't4']);

    await repository.save(current.copyWith(dailyCap: 2));
    expect((await db.doc(path).get()).data()!['tokens'], hasLength(5));
  });

  test('resume stamps resumedAt', () async {
    await repository.resume(settings);
    final watched = await repository.watchSettings().first;
    expect(watched?.resumedAt, isNotNull);
  });

  test('the log is read newest first, skipping malformed events', () async {
    final log = db.collection('users/alice/reminderLog');
    await log.doc('2026-12-08_2000').set({
      'localDate': '2026-12-08',
      'time': '20:00',
      'action': 'sent',
      'reason': null,
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 9, 1)),
    });
    await log.doc('2026-12-09_0900').set({
      'localDate': '2026-12-09',
      'time': '09:00',
      'action': 'suppressed',
      'reason': 'quiet_hours',
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 9, 14)),
    });
    await log.doc('broken').set({
      'action': 'sent',
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 12, 9, 15)),
    });

    final events = await repository.watchLog().first;
    expect(events.map((e) => e.id), ['2026-12-09_0900', '2026-12-08_2000']);
    expect(events.first.reason, SuppressionReason.quietHours);
    expect(events.last.action, ReminderAction.sent);
  });
}
