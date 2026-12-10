import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/repositories/firestore_journal_repository.dart';
import '../../data/repositories/firestore_mood_repository.dart';
import '../../domain/models/journal_entry.dart';
import '../../domain/models/mood_check_in.dart';
import '../../domain/repositories/journal_repository.dart';
import '../../domain/repositories/mood_repository.dart';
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

/// One journal entry by id (editor route argument).
final journalEntryProvider = StreamProvider.family<JournalEntry?, String>(
  (ref, id) => ref.watch(journalRepositoryProvider).watch(id),
);
