import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/pill_label.dart';
import '../../../domain/models/reflective_prompt.dart';

/// The non-diagnostic label every insight carries.
const String notADiagnosis = 'Not a diagnosis or medical advice.';

/// Plain-language titles for pattern insights. They describe what was
/// observed and never name a cause.
abstract final class InsightText {
  static String title(ReflectivePrompt prompt) => switch (prompt.pattern) {
    PromptPattern.lowTag => 'Lower moods on days tagged ${prompt.tag}',
    PromptPattern.highTag => 'Better moods on days tagged ${prompt.tag}',
    PromptPattern.trendDown => 'Your mood has been drifting lower',
    PromptPattern.trendUp => 'Your mood has been drifting higher',
    PromptPattern.steady => 'Your mood has been fairly steady',
    PromptPattern.general => 'A general question',
  };

  /// What the confidence label means, in plain language.
  static String confidence(ReflectivePrompt prompt) =>
      switch (prompt.confidence) {
        PromptConfidence.high =>
          'High: seen on 5 or more days, with a clear difference from your '
              'other days.',
        PromptConfidence.medium =>
          'Medium: seen on at least 3 days. Treat it as a hint, not a '
              'finding.',
        _ =>
          prompt.pattern == PromptPattern.steady
              ? 'No pattern stood out, so this is a neutral question.'
              : 'This is a general question. It is not based on your data.',
      };

  static String sample(ReflectivePrompt prompt) {
    final n = prompt.sampleSize;
    if (n == null) return 'Last 14 days';
    return switch (prompt.pattern) {
      PromptPattern.lowTag || PromptPattern.highTag =>
        'Based on $n tagged ${n == 1 ? 'day' : 'days'} in the last 14 days',
      _ => 'Based on $n check-ins in the last 14 days',
    };
  }
}

/// One pattern insight (stateless). Opening it shows the detail screen.
class InsightCard extends StatelessWidget {
  const InsightCard({super.key, required this.prompt, required this.onOpen});

  final ReflectivePrompt prompt;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      InsightText.title(prompt),
                      style: textTheme.titleMedium,
                    ),
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: AppTheme.secondaryText,
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                prompt.basis,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppTheme.secondaryText,
                ),
              ),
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
                  Text(InsightText.sample(prompt), style: textTheme.bodySmall),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                notADiagnosis,
                style: textTheme.bodySmall?.copyWith(
                  color: AppTheme.secondaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
