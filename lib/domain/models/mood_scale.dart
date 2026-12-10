/// The 5-point mood scale (Section 5): every level has a label and
/// screen-reader text so colour is never the only signal.
abstract final class MoodScale {
  static const int min = 1;
  static const int max = 5;

  /// Scores from lowest to highest.
  static const List<int> scores = [1, 2, 3, 4, 5];

  static const Map<int, String> _labels = {
    1: 'Very low',
    2: 'Low',
    3: 'Okay',
    4: 'Good',
    5: 'Great',
  };

  static bool isValid(int score) => score >= min && score <= max;

  static String label(int score) => _labels[score] ?? 'Unknown';

  /// Spoken description, e.g. "Good, mood 4 of 5".
  static String semantics(int score) => '${label(score)}, mood $score of $max';
}
