import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/telemetry_providers.dart';
import '../../../domain/services/telemetry.dart';
import '../../../core/providers/repository_providers.dart';
import '../../../domain/models/reflective_prompt.dart';
import '../../../domain/repositories/save_outcome.dart';
import '../../../domain/services/reflective_prompt_engine.dart';
import '../../../domain/services/streak.dart';
import '../../auth/application/auth_providers.dart';

final promptEngineProvider = Provider<ReflectivePromptEngine>(
  (ref) => const ReflectivePromptEngine(),
);

/// Reflective prompts are on unless the user turned them off (AI consent).
final promptsEnabledProvider = Provider<bool>(
  (ref) => ref.watch(userProfileProvider).value?.aiConsent.prompts ?? true,
);

/// Today's ranked prompts. Recomputed when a check-in is saved, so Today
/// shows the updated prompt right away. Only today's note is decrypted, and
/// only for the on-device crisis check.
final promptDecisionProvider = Provider<AsyncValue<PromptDecision>>((ref) {
  final recent = ref.watch(recentCheckInsProvider);
  final todayNote = ref.watch(todayCheckInProvider).value?.note;
  final now = ref.watch(clockProvider).now();
  final engine = ref.watch(promptEngineProvider);
  return recent.whenData(
    (checkIns) => engine.decide(checkIns, now, todayNote: todayNote),
  );
});

/// Which of today's prompts is shown. "Another prompt" moves to the next;
/// a new or edited check-in resets to the best one.
class SelectedPrompt extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(todayCheckInProvider.select((c) => c.value?.utcTimestamp));
    return null;
  }

  void next(List<ReflectivePrompt> prompts, ReflectivePrompt current) {
    if (prompts.length < 2) return;
    final index = prompts.indexWhere((p) => p.key == current.key);
    state = prompts[(index + 1) % prompts.length].key;
  }
}

final selectedPromptProvider = NotifierProvider<SelectedPrompt, String?>(
  SelectedPrompt.new,
);

/// The prompt Today shows, or null (crisis, loading or error).
final currentPromptProvider = Provider<ReflectivePrompt?>((ref) {
  final prompts = ref.watch(promptDecisionProvider).value?.prompts;
  if (prompts == null || prompts.isEmpty) return null;
  final key = ref.watch(selectedPromptProvider);
  return prompts.where((p) => p.key == key).firstOrNull ?? prompts.first;
});

/// Feedback given today, by prompt key.
final promptFeedbackProvider = StreamProvider<Map<String, PromptFeedback>>(
  (ref) => ref
      .watch(insightRepositoryProvider)
      .watchFeedback(ref.watch(todayIdProvider)),
);

/// Records helpful / not helpful for [prompt]. The only write a prompt makes.
Future<SaveOutcome> recordPromptFeedback(
  WidgetRef ref,
  ReflectivePrompt prompt,
  PromptFeedback feedback,
) {
  ref.read(analyticsProvider).log(AppEvent.promptFeedbackGiven);
  return ref
      .read(insightRepositoryProvider)
      .recordFeedback(prompt, feedback, localDate: ref.read(todayIdProvider));
}

/// Turns reflective prompts on or off in the profile's AI consent.
Future<void> setPromptsEnabled(WidgetRef ref, {required bool enabled}) async {
  final uid = ref.read(currentUidProvider);
  final profile = ref.read(userProfileProvider).value;
  if (uid == null || profile == null) return;
  await ref
      .read(profileRepositoryProvider)
      .updateConsent(uid, profile.aiConsent.copyWith(prompts: enabled));
}

/// Consecutive days with a check-in (up to the 90 days loaded).
final streakProvider = Provider<int>((ref) {
  final checkIns = ref.watch(recentCheckInsProvider).value ?? const [];
  return Streak.current(checkIns, ref.watch(clockProvider).now());
});
