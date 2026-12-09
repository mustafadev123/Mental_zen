abstract final class CrisisSafety {
  static const _phrases = [
    'kill myself',
    'end my life',
    'self harm',
    'hurt myself',
    'suicide',
  ];

  static bool containsCrisisPhrase(String text) {
    final normalized = text.toLowerCase().trim();
    return _phrases.any(normalized.contains);
  }
}
