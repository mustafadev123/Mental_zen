import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/repository_providers.dart';
import '../../../core/providers/telemetry_providers.dart';
import '../../../data/services/firebase_wellness_model_client.dart';
import '../../../domain/models/user_profile.dart';
import '../../../domain/models/wellness_insight.dart';
import '../../../domain/services/telemetry.dart';
import '../../../domain/services/wellness/vader.dart';
import '../../../domain/services/wellness/wellness_analyzer.dart';
import '../../../domain/services/wellness/wellness_model.dart';
import '../../auth/application/auth_providers.dart';

/// The VADER lexicon, loaded once from the app bundle.
final vaderProvider = FutureProvider<Vader>(
  (ref) async => Vader.fromTsv(
    await rootBundle.loadString('assets/nlp/vader_lexicon.tsv'),
  ),
);

/// Thresholds come from Remote Config (defaults: the evaluated values).
final wellnessAnalyzerProvider = FutureProvider<WellnessAnalyzer>((ref) async {
  final config = ref.watch(currentAppConfigProvider);
  return WellnessAnalyzer(
    await ref.watch(vaderProvider.future),
    minScore: config.wellnessMinScore,
    minEntries: config.wellnessMinEntries,
  );
});

/// Remote Config kill switch for Analyzer B (the server has its own).
final modelSwitchedOnProvider = Provider<bool>(
  (ref) => ref.watch(currentAppConfigProvider).insightsModelEnabled,
);

final wellnessModelClientProvider = Provider<WellnessModelClient>(
  (ref) => FirebaseWellnessModelClient(ref.watch(functionsProvider)),
);

final aiConsentProvider = Provider<AiConsent>(
  (ref) => ref.watch(userProfileProvider).value?.aiConsent ?? const AiConsent(),
);

/// Decrypted entries as the analyzers see them (undecryptable ones skipped).
final wellnessEntriesProvider = Provider<AsyncValue<List<WellnessEntry>>>(
  (ref) => ref
      .watch(journalEntriesProvider)
      .whenData(
        (entries) => [
          for (final e in entries)
            if (e.body != null)
              WellnessEntry(
                localDate: e.localDate,
                text: e.body!,
                tags: e.tags,
              ),
        ],
      ),
);

/// Analyzer A's result; null while Wellness Insights are off.
final wellnessAnalysisProvider = Provider<AsyncValue<WellnessAnalysis>?>((ref) {
  final consent = ref.watch(aiConsentProvider);
  if (!consent.insights) return null;
  if (consent.insightsPaused) {
    return const AsyncData(WellnessAbstain(WellnessAbstainReason.paused));
  }
  final analyzer = ref.watch(wellnessAnalyzerProvider);
  final entries = ref.watch(wellnessEntriesProvider);
  if (analyzer.hasError) {
    return AsyncError(analyzer.error!, analyzer.stackTrace!);
  }
  if (entries.hasError) return AsyncError(entries.error!, entries.stackTrace!);
  final a = analyzer.value;
  final e = entries.value;
  if (a == null || e == null) return const AsyncLoading();
  return AsyncData(a.analyze(e, ref.watch(clockProvider).now()));
});

class ModelInsightsState {
  const ModelInsightsState({
    this.running = false,
    this.cards,
    this.crisis = false,
    this.failure,
    this.sent = 0,
    this.removed = 0,
  });

  final bool running;

  /// Null until the model has run.
  final List<WellnessCard>? cards;
  final bool crisis;
  final WellnessModelFailure? failure;

  /// Entries sent, and personal details removed from them.
  final int sent;
  final int removed;
}

/// Analyzer B. Runs only when the user asks; results stay in memory on this
/// device and are cleared when consent changes or insights are deleted.
class ModelInsights extends Notifier<ModelInsightsState> {
  @override
  ModelInsightsState build() {
    ref.listen(aiConsentProvider, (previous, next) {
      if (!next.modelActive) state = const ModelInsightsState();
    });
    return const ModelInsightsState();
  }

  Future<void> run() async {
    if (state.running ||
        !ref.read(aiConsentProvider).modelActive ||
        !ref.read(modelSwitchedOnProvider)) {
      return;
    }
    final analyzer = await ref.read(wellnessAnalyzerProvider.future);
    final entries = ref.read(wellnessEntriesProvider).value ?? const [];
    final selection = analyzer.select(entries, ref.read(clockProvider).now());
    if (selection.crisis) {
      state = const ModelInsightsState(crisis: true, cards: []);
      return;
    }
    if (selection.entries.length < analyzer.minEntries) return;
    final request = WellnessModelRequest.build(selection.entries);
    ref.read(analyticsProvider).log(AppEvent.wellnessModelRequested);
    state = ModelInsightsState(
      running: true,
      sent: request.entries.length,
      removed: request.removed,
    );
    try {
      final reply = await ref
          .read(wellnessModelClientProvider)
          .analyze(request.entries);
      state = ModelInsightsState(
        crisis: reply.crisis,
        cards: reply.crisis
            ? const []
            : WellnessModelRequest.cardsFrom(reply.cards),
        sent: request.entries.length,
        removed: request.removed,
      );
    } on WellnessModelException catch (e) {
      state = ModelInsightsState(failure: e.failure);
    }
  }

  void clear() => state = const ModelInsightsState();
}

final modelInsightsProvider =
    NotifierProvider<ModelInsights, ModelInsightsState>(ModelInsights.new);

/// Changes the profile's AI consent.
Future<void> updateAiConsent(
  WidgetRef ref,
  AiConsent Function(AiConsent) change,
) async {
  final uid = ref.read(currentUidProvider);
  final profile = ref.read(userProfileProvider).value;
  if (uid == null || profile == null) return;
  await ref
      .read(profileRepositoryProvider)
      .updateConsent(uid, change(profile.aiConsent));
}

/// "Delete derived insights": stored insights and any model results.
Future<int> deleteDerivedInsights(WidgetRef ref) async {
  final removed = await ref.read(insightRepositoryProvider).deleteAll();
  ref.read(modelInsightsProvider.notifier).clear();
  return removed;
}
