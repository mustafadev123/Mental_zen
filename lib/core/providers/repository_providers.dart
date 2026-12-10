import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/firestore_insight_repository.dart';
import '../../data/repositories/firestore_journal_repository.dart';
import '../../data/repositories/firestore_mood_repository.dart';
import '../../data/repositories/firestore_resource_repository.dart';
import '../../data/services/bundled_resources.dart';
import '../../domain/models/journal_entry.dart';
import '../../domain/models/mood_check_in.dart';
import '../../domain/models/wellness_resource.dart';
import '../../domain/repositories/insight_repository.dart';
import '../../domain/repositories/journal_repository.dart';
import '../../domain/repositories/mood_repository.dart';
import '../../domain/repositories/resource_repository.dart';
import '../../domain/services/mood_validator.dart';
import '../../domain/services/text_cipher.dart';
import '../security/journal_encryption.dart';
import 'core_providers.dart';

/// The signed-in user's id. Private screens sit behind the auth gate, so a
/// missing user here is a programming error.
String _requireUid(Ref ref) {
  final uid = ref.watch(currentUidProvider);
  if (uid == null) throw StateError('No signed-in user.');
  return uid;
}

/// Per-account AES-GCM cipher; rebuilt when the user changes.
final textCipherProvider = Provider<TextCipher>(
  (ref) => AesGcmTextCipher(uid: _requireUid(ref)),
);

final moodRepositoryProvider = Provider<MoodRepository>(
  (ref) => FirestoreMoodRepository(
    ref.watch(firestoreProvider),
    ref.watch(textCipherProvider),
    uid: _requireUid(ref),
  ),
);

final journalRepositoryProvider = Provider<JournalRepository>(
  (ref) => FirestoreJournalRepository(
    ref.watch(firestoreProvider),
    ref.watch(textCipherProvider),
    uid: _requireUid(ref),
  ),
);

/// Today's local date id (yyyy-MM-dd).
final todayIdProvider = Provider<String>(
  (ref) => MoodValidator.dateId(ref.watch(clockProvider).now()),
);

/// Today's check-in, or null. Streams from the offline cache first.
final todayCheckInProvider = StreamProvider<MoodCheckIn?>(
  (ref) =>
      ref.watch(moodRepositoryProvider).watchDay(ref.watch(todayIdProvider)),
);

/// All journal entries, newest day first.
final journalEntriesProvider = StreamProvider<List<JournalEntry>>(
  (ref) => ref.watch(journalRepositoryProvider).watchAll(),
);

/// Mood score per day (yyyy-MM-dd → 1..5) for the days the journal covers,
/// for the mood dots in the list. Notes are never decrypted for this.
final journalMoodScoresProvider = StreamProvider<Map<String, int>>((ref) {
  final range = ref.watch(
    journalEntriesProvider.select((entries) {
      final days = (entries.value ?? const <JournalEntry>[])
          .map((e) => e.localDate)
          .toList();
      if (days.isEmpty) return null;
      days.sort();
      return (from: days.first, to: days.last);
    }),
  );
  if (range == null) return Stream.value(const {});
  return ref
      .watch(moodRepositoryProvider)
      .watchRange(range.from, range.to)
      .map((days) => {for (final day in days) day.localDate: day.score});
});

/// The check-in for one local day (yyyy-MM-dd), or null.
final checkInForDayProvider = StreamProvider.family<MoodCheckIn?, String>(
  (ref, localDate) => ref.watch(moodRepositoryProvider).watchDay(localDate),
);

final insightRepositoryProvider = Provider<InsightRepository>(
  (ref) => FirestoreInsightRepository(
    ref.watch(firestoreProvider),
    uid: _requireUid(ref),
  ),
);

/// Check-ins of the last 90 days, oldest first: the prompt engine uses the
/// last 14, the streak the rest. Notes are not decrypted for this.
final recentCheckInsProvider = StreamProvider<List<MoodCheckIn>>((ref) {
  final now = ref.watch(clockProvider).now();
  final from = MoodValidator.dateId(
    DateTime(now.year, now.month, now.day - 89),
  );
  return ref
      .watch(moodRepositoryProvider)
      .watchRange(from, ref.watch(todayIdProvider));
});

final resourceRepositoryProvider = Provider<ResourceRepository>(
  (ref) => FirestoreResourceRepository(
    ref.watch(firestoreProvider),
    () => BundledResources.load(rootBundle),
    uid: _requireUid(ref),
  ),
);

/// All resources, bundled copy first, then collection updates.
final resourcesProvider = StreamProvider<List<WellnessResource>>(
  (ref) => ref.watch(resourceRepositoryProvider).watchResources(),
);

/// Ids of saved resources.
final savedResourceIdsProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(resourceRepositoryProvider).watchSaved(),
);
