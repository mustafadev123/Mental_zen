import 'dart:async';

import 'package:mental_zen/domain/models/journal_entry.dart';
import 'package:mental_zen/domain/models/mood_check_in.dart';
import 'package:mental_zen/domain/models/reflective_prompt.dart';
import 'package:mental_zen/domain/models/user_profile.dart';
import 'package:mental_zen/domain/models/wellness_resource.dart';
import 'package:mental_zen/domain/repositories/insight_repository.dart';
import 'package:mental_zen/domain/repositories/journal_repository.dart';
import 'package:mental_zen/domain/repositories/mood_repository.dart';
import 'package:mental_zen/domain/repositories/profile_repository.dart';
import 'package:mental_zen/domain/repositories/resource_repository.dart';
import 'package:mental_zen/domain/repositories/save_outcome.dart';
import 'package:mental_zen/domain/services/clock.dart';
import 'package:mental_zen/domain/services/timezone_source.dart';

class FixedClock implements Clock {
  FixedClock(this.value);

  DateTime value;

  @override
  DateTime now() => value;
}

class FixedTimezone implements TimezoneSource {
  const FixedTimezone([this.name = 'America/New_York']);

  final String name;

  @override
  Future<String> currentIana() async => name;
}

/// In-memory MoodRepository. [outcome] controls what saves report;
/// set [failNext] to make the next save throw.
class InMemoryMoodRepository implements MoodRepository {
  final Map<String, MoodCheckIn> days = {};
  final _changes = StreamController<void>.broadcast();
  SaveOutcome outcome = SaveOutcome.synced;
  bool failNext = false;
  int saves = 0;

  @override
  Stream<MoodCheckIn?> watchDay(String localDate) async* {
    yield days[localDate];
    await for (final _ in _changes.stream) {
      yield days[localDate];
    }
  }

  @override
  Stream<List<MoodCheckIn>> watchRange(String fromDate, String toDate) async* {
    List<MoodCheckIn> range() =>
        days.values
            .where(
              (m) =>
                  m.localDate.compareTo(fromDate) >= 0 &&
                  m.localDate.compareTo(toDate) <= 0,
            )
            .toList()
          ..sort((a, b) => a.localDate.compareTo(b.localDate));
    yield range();
    await for (final _ in _changes.stream) {
      yield range();
    }
  }

  @override
  Future<SaveOutcome> save(MoodCheckIn checkIn) async {
    saves++;
    if (failNext) {
      failNext = false;
      throw Exception('write failed');
    }
    days[checkIn.localDate] = checkIn;
    _changes.add(null);
    return outcome;
  }

  @override
  Future<void> delete(String localDate) async {
    days.remove(localDate);
    _changes.add(null);
  }
}

/// In-memory JournalRepository with the same version rules as Firestore.
class InMemoryJournalRepository implements JournalRepository {
  final Map<String, JournalEntry> entries = {};
  final _changes = StreamController<void>.broadcast();
  SaveOutcome outcome = SaveOutcome.synced;
  bool failNext = false;
  int creates = 0;
  int updates = 0;
  int deletes = 0;
  bool failNextDelete = false;
  var _next = 0;

  /// Another device saves a new version of [id] (or deletes it with null).
  void remoteEdit(String id, String? body, {List<String>? tags}) {
    final current = entries[id]!;
    if (body == null) {
      entries.remove(id);
    } else {
      entries[id] = JournalEntry(
        id: id,
        body: body,
        tags: tags ?? current.tags,
        localDate: current.localDate,
        version: current.version + 1,
        moodRef: current.moodRef,
      );
    }
    _changes.add(null);
  }

  List<JournalEntry> _sorted() =>
      entries.values.toList()
        ..sort((a, b) => b.localDate.compareTo(a.localDate));

  @override
  Stream<List<JournalEntry>> watchAll() async* {
    yield _sorted();
    await for (final _ in _changes.stream) {
      yield _sorted();
    }
  }

  @override
  Stream<JournalEntry?> watch(String id) async* {
    yield entries[id];
    await for (final _ in _changes.stream) {
      yield entries[id];
    }
  }

  @override
  String newId() => 'entry-${++_next}';

  void _maybeFail() {
    if (failNext) {
      failNext = false;
      throw Exception('write failed');
    }
  }

  @override
  Future<SaveOutcome> create(String id, JournalDraft draft) async {
    creates++;
    _maybeFail();
    entries[id] = _toEntry(id, draft, 1);
    _changes.add(null);
    return outcome;
  }

  @override
  Future<SaveOutcome> update(
    String id,
    JournalDraft draft, {
    required int version,
  }) async {
    updates++;
    _maybeFail();
    final current = entries[id];
    if (current == null || version != current.version + 1) {
      throw JournalConflict(current);
    }
    entries[id] = _toEntry(id, draft, version);
    _changes.add(null);
    return outcome;
  }

  @override
  Future<void> delete(String id) async {
    deletes++;
    if (failNextDelete) {
      failNextDelete = false;
      throw Exception('delete failed');
    }
    entries.remove(id);
    _changes.add(null);
  }

  JournalEntry _toEntry(String id, JournalDraft draft, int version) =>
      JournalEntry(
        id: id,
        body: draft.body,
        tags: draft.tags,
        localDate: draft.localDate,
        version: version,
        moodRef: draft.moodRef,
        syncPending: outcome == SaveOutcome.pendingSync,
      );
}

class InMemoryInsightRepository implements InsightRepository {
  /// localDate → prompt key → feedback.
  final Map<String, Map<String, PromptFeedback>> feedback = {};
  final List<ReflectivePrompt> recorded = [];
  final _changes = StreamController<void>.broadcast();
  bool failNext = false;

  @override
  Stream<Map<String, PromptFeedback>> watchFeedback(String localDate) async* {
    yield Map.of(feedback[localDate] ?? const {});
    await for (final _ in _changes.stream) {
      yield Map.of(feedback[localDate] ?? const {});
    }
  }

  @override
  Future<SaveOutcome> recordFeedback(
    ReflectivePrompt prompt,
    PromptFeedback value, {
    required String localDate,
  }) async {
    if (failNext) {
      failNext = false;
      throw Exception('write failed');
    }
    recorded.add(prompt);
    (feedback[localDate] ??= {})[prompt.key] = value;
    _changes.add(null);
    return SaveOutcome.synced;
  }
}

class InMemoryProfileRepository implements ProfileRepository {
  InMemoryProfileRepository([this.profile]);

  UserProfile? profile;
  final _changes = StreamController<void>.broadcast();

  @override
  Stream<UserProfile?> watch(String uid) async* {
    yield profile;
    await for (final _ in _changes.stream) {
      yield profile;
    }
  }

  @override
  Future<void> completeOnboarding({
    required String uid,
    required String timezone,
    required bool remindersOptIn,
  }) async {
    profile = UserProfile(
      uid: uid,
      timezone: timezone,
      aiConsent: const AiConsent(),
    );
    _changes.add(null);
  }

  @override
  Future<void> updateConsent(String uid, AiConsent consent) async {
    final current = profile!;
    profile = UserProfile(
      uid: current.uid,
      timezone: current.timezone,
      aiConsent: consent,
      createdAt: current.createdAt,
    );
    _changes.add(null);
  }
}

class InMemoryResourceRepository implements ResourceRepository {
  InMemoryResourceRepository([List<WellnessResource>? resources])
    : resources = resources ?? sampleResources;

  final List<WellnessResource> resources;
  final Set<String> saved = {};
  final _changes = StreamController<void>.broadcast();
  bool failNext = false;
  SaveOutcome outcome = SaveOutcome.synced;

  static final sampleResources = [
    const WellnessResource(
      id: '988-lifeline',
      title: '988 Suicide & Crisis Lifeline',
      category: ResourceCategory.crisis,
      summary: 'Call or text 988, any time.',
      source: '988 Lifeline',
      sourceUrl: 'https://988lifeline.org/',
      steps: [],
      isCrisis: true,
    ),
    const WellnessResource(
      id: 'box-breathing',
      title: 'Box breathing',
      category: ResourceCategory.breathing,
      summary: 'Breathe in, hold, out and hold for four counts each.',
      source: 'Cleveland Clinic',
      sourceUrl: 'https://health.clevelandclinic.org/box-breathing-benefits',
      steps: ['Breathe in for 4.', 'Hold for 4.', 'Breathe out for 4.'],
      isCrisis: false,
    ),
    const WellnessResource(
      id: 'nhlbi-sleep-habits',
      title: 'Healthy sleep habits',
      category: ResourceCategory.sleep,
      summary: 'Small routines that support better sleep.',
      source: 'NHLBI',
      sourceUrl: 'https://www.nhlbi.nih.gov/health/sleep/healthy-sleep-habits',
      steps: [],
      isCrisis: false,
    ),
  ];

  @override
  Stream<List<WellnessResource>> watchResources() =>
      Stream.value(List.of(resources));

  @override
  Stream<Set<String>> watchSaved() async* {
    yield Set.of(saved);
    await for (final _ in _changes.stream) {
      yield Set.of(saved);
    }
  }

  Future<SaveOutcome> _write(void Function() change) async {
    if (failNext) {
      failNext = false;
      throw Exception('write failed');
    }
    change();
    _changes.add(null);
    return outcome;
  }

  @override
  Future<SaveOutcome> save(String resourceId) =>
      _write(() => saved.add(resourceId));

  @override
  Future<SaveOutcome> unsave(String resourceId) =>
      _write(() => saved.remove(resourceId));

  @override
  Future<SaveOutcome> clearSaved() => _write(saved.clear);
}
