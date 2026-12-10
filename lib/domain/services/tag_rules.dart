/// Tag limits shared by check-ins and journal entries (Section 8):
/// 0–5 tags, each 1–20 characters, no duplicates.
abstract final class TagRules {
  static const int maxTags = 5;
  static const int maxLength = 20;

  /// Offered as chips; users can add their own.
  static const List<String> suggested = [
    'sleep',
    'studies',
    'exams',
    'work',
    'family',
    'friends',
    'exercise',
  ];

  static String? validate(List<String> tags) {
    if (tags.length > maxTags) return 'Choose no more than five tags.';
    for (final tag in tags) {
      if (tag.trim().isEmpty || tag.length > maxLength) {
        return 'Each tag must be 1 to $maxLength characters.';
      }
    }
    if (tags.toSet().length != tags.length) return 'Tags must be unique.';
    return null;
  }

  /// Lower-case, trimmed form used for storage and search.
  static String normalize(String tag) => tag.trim().toLowerCase();
}
