import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/models/journal_entry.dart';

class SharedPreferencesJournalRepository {
  SharedPreferencesJournalRepository(this.preferences);

  final SharedPreferencesAsync preferences;
  static const _prefix = 'mental_zen_journal_';

  Future<void> save(JournalEntry entry) {
    return preferences.setString(
      '$_prefix${entry.id}',
      jsonEncode({
        'id': entry.id,
        'ciphertext': entry.ciphertext,
        'nonce': entry.nonce,
        'authenticationTag': entry.authenticationTag,
        'encryptionVersion': entry.encryptionVersion,
        'tags': entry.tags,
        'localDate': entry.localDate,
        'createdAt': entry.createdAt.toUtc().toIso8601String(),
        'updatedAt': entry.updatedAt.toUtc().toIso8601String(),
        'version': entry.version,
      }),
    );
  }

  Future<List<JournalEntry>> getAll() async {
    final keys = await preferences.getKeys();
    final entries = <JournalEntry>[];
    for (final key in keys.where((key) => key.startsWith(_prefix))) {
      final raw = await preferences.getString(key);
      if (raw == null) continue;
      final map = jsonDecode(raw) as Map<String, Object?>;
      entries.add(
        JournalEntry(
          id: map['id'] as String,
          ciphertext: map['ciphertext'] as String,
          nonce: map['nonce'] as String,
          authenticationTag: map['authenticationTag'] as String,
          encryptionVersion: map['encryptionVersion'] as int,
          tags: List<String>.from(map['tags'] as List),
          localDate: map['localDate'] as String,
          createdAt: DateTime.parse(map['createdAt'] as String),
          updatedAt: DateTime.parse(map['updatedAt'] as String),
          version: map['version'] as int,
        ),
      );
    }
    entries.sort((a, b) => b.localDate.compareTo(a.localDate));
    return entries;
  }

  Future<void> delete(String id) => preferences.remove('$_prefix$id');
}
