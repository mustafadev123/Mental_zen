/// Crisis-language detection. Conservative on purpose: a false alarm only
/// shows crisis support, a miss could hide it. Matching text is never
/// analyzed or sent to a language model.
abstract final class CrisisSafety {
  static const _phrases = [
    'kill myself',
    'killing myself',
    'end my life',
    'ending my life',
    'take my own life',
    'want to die',
    'wanna die',
    'better off dead',
    'no reason to live',
    'end it all',
    'self harm',
    'self-harm',
    'selfharm',
    'hurt myself',
    'hurting myself',
    'cut myself',
    'cutting myself',
    'suicide',
    'suicidal',
    'overdose',
  ];

  static bool containsCrisisPhrase(String text) {
    final normalized = text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
    return _phrases.any(normalized.contains);
  }
}
