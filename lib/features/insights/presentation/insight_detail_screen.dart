import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';
import '../../today/application/prompt_providers.dart';
import '../../today/presentation/prompt_feedback_row.dart';
import 'insight_card.dart';

/// Insight detail: receives an insight id and shows its basis, confidence,
/// sample size and feedback buttons.
class InsightDetailScreen extends ConsumerWidget {
  const InsightDetailScreen({super.key, required this.insightId});

  final String insightId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final decision = ref.watch(promptDecisionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Insight')),
      body: decision.when(
        skipLoadingOnReload: true,
        loading: () => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Loading insight…'),
            ],
          ),
        ),
        error: (_, _) => ResponsivePage(
          child: StatusCard(
            icon: Icons.cloud_off_outlined,
            title: 'Couldn\'t load this insight',
            body: 'Check your connection and try again.',
            action: OutlinedButton(
              onPressed: () => ref.invalidate(promptDecisionProvider),
              child: const Text('Retry'),
            ),
          ),
        ),
        data: (decision) {
          final prompt = decision.prompts
              .where((p) => p.key == insightId && p.isPersonal)
              .firstOrNull;
          if (prompt == null) {
            return const ResponsivePage(
              child: StatusCard(
                icon: Icons.update_rounded,
                title: 'This insight is no longer current',
                body:
                    'Insights update as you check in. Go back to see the '
                    'current ones.',
              ),
            );
          }
          final textTheme = Theme.of(context).textTheme;
          final feedback = ref.watch(promptFeedbackProvider).value?[prompt.key];
          Widget section(String title, Widget body) => Padding(
            padding: const EdgeInsets.only(bottom: 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Semantics(
                  header: true,
                  child: Text(title, style: textTheme.titleSmall),
                ),
                const SizedBox(height: 6),
                body,
              ],
            ),
          );
          final muted = textTheme.bodyMedium?.copyWith(
            color: AppTheme.secondaryText,
          );

          return ResponsivePage(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(InsightText.title(prompt), style: textTheme.headlineSmall),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (prompt.confidence != null)
                      PillLabel(
                        text: prompt.confidence!.label,
                        color: AppTheme.mint,
                      ),
                    Text(
                      InsightText.sample(prompt),
                      style: textTheme.bodySmall,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                section('What we noticed', Text(prompt.basis, style: muted)),
                section(
                  'Confidence',
                  Text(InsightText.confidence(prompt), style: muted),
                ),
                section(
                  'A question to reflect on',
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(prompt.question, style: textTheme.titleMedium),
                      const SizedBox(height: 12),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: FilledButton.icon(
                          onPressed: () => Navigator.of(context).pushNamed(
                            AppRoutes.journalEditor,
                            arguments: JournalEditorArgs(
                              prefilledPrompt: prompt.question,
                            ),
                          ),
                          icon: const Icon(Icons.edit_outlined, size: 18),
                          label: const Text('Write about it'),
                        ),
                      ),
                    ],
                  ),
                ),
                section(
                  'How this works',
                  Text(
                    'Mental Zen compares your mood scores and tags from the '
                    'last 14 days, on this device. It never reads your '
                    'journal or notes for this. It is a simple rule-based '
                    'pattern finder, not a trained model, and a pattern is '
                    'not a cause.',
                    style: muted,
                  ),
                ),
                PromptFeedbackRow(prompt: prompt, feedback: feedback),
                const SizedBox(height: 16),
                Text(notADiagnosis, style: textTheme.bodySmall),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () =>
                        Navigator.of(context).pushNamed(AppRoutes.crisis),
                    icon: const Icon(Icons.support_agent_rounded, size: 18),
                    label: const Text('Need support now?'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
