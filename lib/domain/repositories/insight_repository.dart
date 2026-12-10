import '../models/reflective_prompt.dart';
import 'save_outcome.dart';

/// users/{uid}/insights: prompts the user has reacted to (Section 8:
/// type, text, basis, confidence, source, optional feedback). Derived data
/// the user can delete; it never contains journal or note text.
abstract interface class InsightRepository {
  /// Feedback given on [localDate], keyed by [ReflectivePrompt.key].
  Stream<Map<String, PromptFeedback>> watchFeedback(String localDate);

  /// Records (or changes) the user's feedback on [prompt] for [localDate].
  Future<SaveOutcome> recordFeedback(
    ReflectivePrompt prompt,
    PromptFeedback feedback, {
    required String localDate,
  });

  /// Deletes every derived insight (Wellness Insights' "Delete derived
  /// insights"). Returns how many were removed.
  Future<int> deleteAll();
}
