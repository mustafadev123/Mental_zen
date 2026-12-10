/// Safety filter for prompt wording (Section 5): a prompt must be a
/// question of at most 40 words with no diagnostic, causal or absolute
/// claims. Templates are checked by tests; language-model output that fails
/// is replaced by the template.
abstract final class PromptSafetyFilter {
  static const int maxWords = 40;

  static const List<String> _diagnostic = [
    'depress',
    'anxiety disorder',
    'disorder',
    'bipolar',
    'ptsd',
    'adhd',
    'diagnos',
    'symptom',
    'mental illness',
    'clinical',
    'patholog',
    'therapy',
    'medication',
  ];

  static const List<String> _causal = [
    'because',
    'causes',
    'caused',
    'leads to',
    'led to',
    'due to',
    'results in',
    'makes you',
  ];

  static const List<String> _absolute = [
    'always',
    'never',
    'everyone',
    'nobody',
    'nothing',
    'definitely',
    'certainly',
    'clearly',
    'obviously',
    'you are',
    "you're",
  ];

  static int wordCount(String text) =>
      text.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

  /// The first rule [text] breaks, or null if it passes.
  static String? violation(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 'empty';
    if (!trimmed.endsWith('?')) return 'not a question';
    if (wordCount(trimmed) > maxWords) return 'longer than $maxWords words';
    final lower = ' ${trimmed.toLowerCase()} ';
    for (final (terms, kind) in [
      (_diagnostic, 'diagnostic'),
      (_causal, 'causal'),
      (_absolute, 'absolute'),
    ]) {
      for (final term in terms) {
        if (RegExp('\\b${RegExp.escape(term)}').hasMatch(lower)) {
          return '$kind term "$term"';
        }
      }
    }
    return null;
  }

  static bool passes(String text) => violation(text) == null;

  /// The same rules for statements (insight cards): at most [maxWords]
  /// words, no diagnostic, causal or absolute terms; need not be a question.
  static String? statementViolation(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return 'empty';
    return violation(trimmed.endsWith('?') ? trimmed : '$trimmed?');
  }
}
