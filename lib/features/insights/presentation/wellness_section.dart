import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/repository_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../core/widgets/status_card.dart';
import '../../../domain/models/wellness_insight.dart';
import '../../../domain/services/wellness/wellness_model.dart';
import '../../resources/presentation/crisis_support_card.dart';
import '../../resources/presentation/resource_card.dart';
import '../application/wellness_providers.dart';
import 'insight_card.dart';

/// Wellness Insights (Master's feature) on the Insights tab: off by
/// default; on-device cards (Analyzer A) and, if allowed, AI model cards
/// on request (Analyzer B).
class WellnessInsightsSection extends ConsumerWidget {
  const WellnessInsightsSection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final consent = ref.watch(aiConsentProvider);
    final analysis = ref.watch(wellnessAnalysisProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text('Wellness Insights', style: textTheme.titleLarge),
              ),
            ),
            if (consent.insights)
              TextButton(
                onPressed: () =>
                    Navigator.of(context).pushNamed(AppRoutes.privacy),
                child: const Text('Manage'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (analysis == null)
          StatusCard(
            icon: Icons.auto_awesome_outlined,
            title: 'Wellness Insights are off',
            body:
                'Opt in to see patterns in the tone of your journal, with '
                'sample sizes and cited coping ideas. Off by default.',
            action: FilledButton.tonal(
              onPressed: () =>
                  Navigator.of(context).pushNamed(AppRoutes.wellnessConsent),
              child: const Text('Learn more'),
            ),
          )
        else
          ...analysis.when(
            loading: () => const [
              Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Analyzing your entries on this device…'),
                  ],
                ),
              ),
            ],
            error: (_, _) => [
              StatusCard(
                icon: Icons.error_outline_rounded,
                title: 'Couldn\'t analyze your entries',
                body: 'Your journal is safe. Try again in a moment.',
                action: OutlinedButton(
                  onPressed: () => ref.invalidate(journalEntriesProvider),
                  child: const Text('Retry'),
                ),
              ),
            ],
            data: (result) => _results(context, ref, result),
          ),
        if (consent.modelActive && analysis?.value is! WellnessCrisis)
          const _ModelArea(),
      ],
    );
  }

  List<Widget> _results(
    BuildContext context,
    WidgetRef ref,
    WellnessAnalysis result,
  ) {
    return switch (result) {
      WellnessCrisis() => [const _CrisisNotice()],
      WellnessAbstain(reason: WellnessAbstainReason.paused) => [
        StatusCard(
          icon: Icons.pause_circle_outline_rounded,
          title: 'Wellness Insights are paused',
          body: 'Nothing is analyzed while paused.',
          action: OutlinedButton(
            onPressed: () =>
                updateAiConsent(ref, (c) => c.copyWith(insightsPaused: false)),
            child: const Text('Resume'),
          ),
        ),
      ],
      WellnessAbstain(
        reason: WellnessAbstainReason.notEnoughEntries,
        :final have,
        :final need,
      ) =>
        [
          StatusCard(
            icon: Icons.edit_note_rounded,
            title: 'Not enough entries yet ($have of $need)',
            body:
                'Insights need at least $need journal entries from the '
                'last 30 days, so a few days can\'t mislead.',
          ),
        ],
      WellnessAbstain() => [
        const StatusCard(
          icon: Icons.visibility_off_outlined,
          title: 'No clear pattern yet',
          body:
              'Nothing stands out strongly enough. We\'d rather show '
              'nothing than guess.',
        ),
      ],
      WellnessCards(:final cards, :final entriesAnalyzed) => [
        Text(
          'From $entriesAnalyzed entries in the last 30 days, analyzed on '
          'this device.',
          style: Theme.of(context).textTheme.bodySmall
              ?.copyWith(color: AppTheme.secondaryText),
        ),
        const SizedBox(height: 8),
        for (final card in cards) ...[
          WellnessInsightCard(card: card),
          const SizedBox(height: 10),
        ],
      ],
    };
  }
}

class _CrisisNotice extends StatelessWidget {
  const _CrisisNotice();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Some recent entries mention crisis, so no insights are shown. '
          'Support is available right now.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        CrisisSupportCard(
          onOpen: () => Navigator.of(context).pushNamed(AppRoutes.crisis),
        ),
      ],
    );
  }
}

class _ModelArea extends ConsumerWidget {
  const _ModelArea();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final state = ref.watch(modelInsightsProvider);
    // The model gets the same minimum as the on-device analyzer.
    final analysis = ref.watch(wellnessAnalysisProvider)?.value;
    final enough =
        analysis is WellnessCards ||
        (analysis is WellnessAbstain &&
            analysis.reason == WellnessAbstainReason.noClearPattern);

    final cards = state.cards;
    if (!ref.watch(modelSwitchedOnProvider)) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Text(
          'The AI model is switched off for now. On-device insights keep '
          'working.',
          style: textTheme.bodySmall?.copyWith(color: AppTheme.secondaryText),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('AI model', style: textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Sends recent entries with names, places, numbers, emails and '
            'links removed on this phone. Nothing is sent until you tap.',
            style: textTheme.bodySmall?.copyWith(color: AppTheme.secondaryText),
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              onPressed: enough && !state.running
                  ? () => ref.read(modelInsightsProvider.notifier).run()
                  : null,
              icon: state.running
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.auto_awesome_outlined, size: 18),
              label: Text(state.running ? 'Asking…' : 'Ask the AI model'),
            ),
          ),
          if (state.failure != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(switch (state.failure!) {
                WellnessModelFailure.off =>
                  'The AI model is switched off right now. On-device '
                      'insights still work.',
                WellnessModelFailure.notAllowed =>
                  'The AI model isn\'t allowed in your settings.',
                WellnessModelFailure.unavailable =>
                  'The AI model is unavailable. On-device insights '
                      'still work; try again later.',
              }, style: textTheme.bodyMedium),
            ),
          if (state.crisis) ...[
            const SizedBox(height: 8),
            const _CrisisNotice(),
          ] else if (cards != null) ...[
            const SizedBox(height: 8),
            Text(
              'Sent ${state.sent} entries with ${state.removed} personal '
              '${state.removed == 1 ? 'detail' : 'details'} removed.',
              style: textTheme.bodySmall?.copyWith(
                color: AppTheme.secondaryText,
              ),
            ),
            const SizedBox(height: 8),
            if (cards.isEmpty)
              const StatusCard(
                icon: Icons.visibility_off_outlined,
                title: 'The AI model found no clear pattern',
                body: 'It abstains rather than guess.',
              )
            else
              for (final card in cards) ...[
                WellnessInsightCard(card: card),
                const SizedBox(height: 10),
              ],
          ],
        ],
      ),
    );
  }
}

/// One Wellness Insights card: observation, basis, sample size,
/// confidence, and a coping idea linked to its cited resource.
class WellnessInsightCard extends ConsumerWidget {
  const WellnessInsightCard({super.key, required this.card});

  final WellnessCard card;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final resource = ref
        .watch(resourcesProvider)
        .value
        ?.where((r) => r.id == card.copingResourceId)
        .firstOrNull;
    final saved = ref.watch(savedResourceIdsProvider).value ?? const {};

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                PillLabel(text: card.kind.label, color: AppTheme.periwinkle),
                PillLabel(
                  text: card.source.label,
                  color: card.source == WellnessSource.model
                      ? AppTheme.warning
                      : AppTheme.mint,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(card.text, style: textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(card.basis, style: textTheme.bodySmall),
            const SizedBox(height: 6),
            Text(
              'Based on ${card.sampleSize} entries · '
              '${card.confidence.label} · $notADiagnosis',
              style: textTheme.bodySmall?.copyWith(
                color: AppTheme.secondaryText,
              ),
            ),
            const Divider(height: 24),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.spa_outlined, size: 20, color: AppTheme.mint),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(card.copingText, style: textTheme.bodyMedium),
                      if (resource != null)
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: EdgeInsets.zero,
                            alignment: Alignment.centerLeft,
                          ),
                          onPressed: () {
                            final isSaved = saved.contains(resource.id);
                            showResourceSheet(
                              context,
                              resource: resource,
                              saved: isSaved,
                              onToggleSaved: () {
                                final repository = ref.read(
                                  resourceRepositoryProvider,
                                );
                                isSaved
                                    ? repository.unsave(resource.id)
                                    : repository.save(resource.id);
                              },
                            );
                          },
                          child: Text(
                            '${resource.title} · ${resource.source}',
                            textAlign: TextAlign.start,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
