import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mental_zen/core/security/journal_encryption.dart';
import 'package:mental_zen/data/repositories/firestore_insight_repository.dart';
import 'package:mental_zen/data/repositories/firestore_journal_repository.dart';
import 'package:mental_zen/data/repositories/firestore_mood_repository.dart';
import 'package:mental_zen/domain/models/journal_entry.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/models/reflective_prompt.dart';
import 'package:mental_zen/domain/repositories/journal_repository.dart';

const _uid = 'alice';
const _secret = 'Exam week felt heavy but the walk helped.';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeFirebaseFirestore db;
  late FirestoreJournalRepository journal;
  late FirestoreMoodRepository moods;

  setUp(() {
    FlutterSecureStorage.setMockInitialValues({});
    db = FakeFirebaseFirestore();
    final cipher = AesGcmTextCipher(uid: _uid);
    journal = FirestoreJournalRepository(db, cipher, uid: _uid);
    moods = FirestoreMoodRepository(db, cipher, uid: _uid);
  });

  Future<Map<String, Object?>> stored(String path) async =>
      (await db.doc(path).get()).data()!;

  group('journal entries', () {
    test('stores only ciphertext and IV, never the plaintext body', () async {
      final id = journal.newId();
      await journal.create(
        id,
        const JournalDraft(body: _secret, localDate: '2026-12-09'),
      );

      final data = await stored('users/$_uid/entries/$id');
      expect(
        data.keys,
        containsAll(['ciphertext', 'iv', 'tags', 'localDate', 'version']),
      );
      expect(data.keys, isNot(contains('body')));
      expect(
        jsonEncode(data.map((k, v) => MapEntry(k, '$v'))),
        isNot(contains('walk')),
      );
      expect(base64Decode(data['iv']! as String), hasLength(12));
      expect(data['version'], 1);
    });

    test('decrypts entries back for the owner', () async {
      final id = journal.newId();
      await journal.create(
        id,
        const JournalDraft(
          body: _secret,
          localDate: '2026-12-09',
          tags: ['exams'],
        ),
      );

      final entries = await journal.watchAll().first;
      expect(entries.single.body, _secret);
      expect(entries.single.tags, ['exams']);
    });

    test('update writes the next version and new ciphertext', () async {
      final id = journal.newId();
      const draft = JournalDraft(body: 'first', localDate: '2026-12-09');
      await journal.create(id, draft);
      final before = await stored('users/$_uid/entries/$id');

      await journal.update(
        id,
        const JournalDraft(body: 'second', localDate: '2026-12-09'),
        version: 2,
      );

      final after = await stored('users/$_uid/entries/$id');
      expect(after['version'], 2);
      expect(after['ciphertext'], isNot(before['ciphertext']));
      expect((await journal.watch(id).first)!.body, 'second');
    });

    test('moodRef is stored as a reference to the same-day check-in', () async {
      final id = journal.newId();
      await journal.create(
        id,
        const JournalDraft(
          body: _secret,
          localDate: '2026-12-09',
          moodRef: '2026-12-09',
        ),
      );
      final data = await stored('users/$_uid/entries/$id');
      expect(
        (data['moodRef']! as DocumentReference).path,
        'users/$_uid/moods/2026-12-09',
      );
      expect((await journal.watch(id).first)!.moodRef, '2026-12-09');
    });

    test('ciphertext copied onto another entry cannot be decrypted', () async {
      final id = journal.newId();
      await journal.create(
        id,
        const JournalDraft(body: _secret, localDate: '2026-12-09'),
      );
      final original = await stored('users/$_uid/entries/$id');
      await db.doc('users/$_uid/entries/copy').set({
        ...original,
        'localDate': '2026-12-08',
      });

      final copy = await journal.watch('copy').first;
      expect(copy!.body, isNull);
      expect(copy.canDecrypt, isFalse);
    });
  });

  group('journal conflicts', () {
    const v1 = JournalDraft(body: 'v1', localDate: '2026-12-09');
    const phone = JournalDraft(body: 'phone text', localDate: '2026-12-09');

    test('a stale version is reported with the newest entry', () async {
      await journal.create('e1', v1);
      await journal.update(
        'e1',
        const JournalDraft(body: 'laptop text', localDate: '2026-12-09'),
        version: 2,
      );

      await expectLater(
        journal.update('e1', phone, version: 2),
        throwsA(
          isA<JournalConflict>()
              .having((c) => c.current?.version, 'version', 2)
              .having((c) => c.current?.body, 'body', 'laptop text'),
        ),
      );
      final data = await stored('users/$_uid/entries/e1');
      expect(data['version'], 2, reason: 'nothing was overwritten');
    });

    test('updating an entry deleted elsewhere is a conflict', () async {
      await journal.create('e1', v1);
      await db.doc('users/$_uid/entries/e1').delete();

      await expectLater(
        journal.update('e1', phone, version: 2),
        throwsA(
          isA<JournalConflict>().having((c) => c.current, 'current', isNull),
        ),
      );
    });
  });

  group('mood check-ins', () {
    MoodCheckIn checkIn({int score = 2, String? note}) => MoodCheckIn(
      score: score,
      localDate: '2026-12-09',
      utcTimestamp: DateTime.utc(2026, 12, 9, 22),
      timezone: 'America/New_York',
      tags: const ['exams'],
      note: note,
    );

    test('a second check-in the same day edits the first', () async {
      await moods.save(checkIn(score: 2));
      await moods.save(checkIn(score: 4));

      final all = await db.collection('users/$_uid/moods').get();
      expect(all.docs, hasLength(1));
      expect(all.docs.single.id, '2026-12-09');
      expect(all.docs.single.data()['score'], 4);
      expect(all.docs.single.data()['timezone'], 'America/New_York');
    });

    test(
      'the note is encrypted and readable only through the day view',
      () async {
        await moods.save(checkIn(note: 'rough night'));

        final data = await stored('users/$_uid/moods/2026-12-09');
        expect(data.keys, isNot(contains('note')));
        expect('${data['noteCiphertext']}', isNot(contains('rough')));
        expect((await moods.watchDay('2026-12-09').first)!.note, 'rough night');

        final range = await moods.watchRange('2026-12-01', '2026-12-31').first;
        expect(range.single.note, isNull, reason: 'aggregates never see notes');
        expect(range.single.score, 2);
      },
    );

    test('clearing the note removes its ciphertext', () async {
      await moods.save(checkIn(note: 'rough night'));
      await moods.save(checkIn());

      final data = await stored('users/$_uid/moods/2026-12-09');
      expect(data.containsKey('noteCiphertext'), isFalse);
      expect(data.containsKey('noteIv'), isFalse);
    });

    test('range returns only days inside the window, oldest first', () async {
      for (final day in ['2026-11-30', '2026-12-02', '2026-12-01']) {
        await moods.save(
          MoodCheckIn(
            score: 3,
            localDate: day,
            utcTimestamp: DateTime.utc(2026, 12, 1),
            timezone: 'UTC',
          ),
        );
      }
      final range = await moods.watchRange('2026-12-01', '2026-12-31').first;
      expect(range.map((m) => m.localDate), ['2026-12-01', '2026-12-02']);
    });
  });

  group('insights', () {
    const prompt = ReflectivePrompt(
      key: 'low_tag-exams',
      question: 'Days tagged "exams" were more often low days for you?',
      basis: 'Low mood on 4 of 5 days tagged exams, vs. 6 of 14 overall.',
      pattern: PromptPattern.lowTag,
      source: PromptSource.pattern,
      confidence: PromptConfidence.high,
      tag: 'exams',
    );

    test(
      'feedback creates one insight per prompt and day, then updates it',
      () async {
        final insights = FirestoreInsightRepository(db, uid: _uid);
        await insights.recordFeedback(
          prompt,
          PromptFeedback.helpful,
          localDate: '2026-12-09',
        );
        await insights.recordFeedback(
          prompt,
          PromptFeedback.notHelpful,
          localDate: '2026-12-09',
        );

        final docs = await db.collection('users/$_uid/insights').get();
        expect(docs.docs, hasLength(1));
        final data = docs.docs.single.data();
        expect(data['type'], 'low_tag');
        expect(data['confidence'], 'high');
        expect(data['source'], 'pattern');
        expect(data['feedback'], 'not_helpful');
        expect(data['basis'], prompt.basis);

        final feedback = await insights.watchFeedback('2026-12-09').first;
        expect(feedback, {'low_tag-exams': PromptFeedback.notHelpful});
        expect(await insights.watchFeedback('2026-12-08').first, isEmpty);
      },
    );

    test('document ids are safe for any tag name', () {
      expect(
        FirestoreInsightRepository.docId('2026-12-09', 'low_tag-a/b c'),
        '2026-12-09_low_tag-a-b-c',
      );
    });
  });
}
