import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/repository_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/models/reflective_prompt.dart';
import '../../../domain/repositories/save_outcome.dart';
import '../../../domain/services/reflective_prompt_engine.dart';
import '../application/prompt_providers.dart';

/// Today's reflective prompt with "Why?", feedback, "Another prompt" and
/// "Write about it". Accepting only opens the editor pre-filled; nothing is
/// written except the feedback the user chooses to give.
class ReflectivePromptCard extends ConsumerWidget {
  const ReflectivePromptCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(promptsEnabledProvider)) {
      return _PromptsOff(onTurnOn: () => setPromptsEnabled(ref, enabled: true));
    }
    final decision = ref.watch(promptDecisionProvider);
    return decision.when(
      skipLoadingOnReload: true,
      loading: () => const _Shell(
        child: Row(
          children: [
            SizedBox.square(
              dimension: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Finding today\'s prompt…')),
          ],
        ),
      ),
      error: (_, _) => _Shell(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Couldn\'t load today\'s prompt.'),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => ref.invalidate(recentCheckInsProvider),
              child: const Text('Retry loading'),
            ),
          ],
        ),
      ),
      data: (decision) {
        if (decision.isCrisis) return const _CrisisPause();
        final prompt = ref.watch(currentPromptProvider);
        if (prompt == null) return const SizedBox.shrink();
        return _PromptBody(decision: decision, prompt: prompt);
      },
    );
  }
}

class _Shell extends StatelessWidget {
  const _Shell({required this.child, this.color});

  final Widget child;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: color,
      child: Padding(padding: const EdgeInsets.all(20), child: child),
    );
  }
}

class _PromptBody extends ConsumerWidget {
  const _PromptBody({required this.decision, required this.prompt});

  final PromptDecision decision;
  final ReflectivePrompt prompt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final feedback = ref.watch(promptFeedbackProvider).value?[prompt.key];
    final general = prompt.pattern == PromptPattern.general;
    final notEnough = decision.abstainReason == AbstainReason.notEnoughCheckIns;

    return _Shell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _Label(
                text: general ? 'General prompt' : 'Reflective prompt',
                color: general ? AppTheme.secondaryText : AppTheme.periwinkle,
              ),
              if (prompt.confidence != null)
                _Label(text: prompt.confidence!.label, color: AppTheme.mint),
            ],
          ),
          const SizedBox(height: 12),
          Text(prompt.question, style: textTheme.titleMedium),
          const SizedBox(height: 10),
          if (notEnough) ...[
            Semantics(
              label:
                  '${decision.progress} for a personal prompt in the last '
                  '14 days',
              excludeSemantics: true,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    decision.progress,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppTheme.secondaryText,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value:
                          decision.validCheckIns /
                          PromptDecision.requiredCheckIns,
                      minHeight: 6,
                    ),
                  ),
                ],
              ),
            ),
          ] else if (!general)
            Text(
              prompt.basis,
              style: textTheme.bodySmall?.copyWith(
                color: AppTheme.secondaryText,
              ),
            ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => Navigator.of(context).pushNamed(
                  AppRoutes.journalEditor,
                  arguments: JournalEditorArgs(
                    prefilledPrompt: prompt.question,
                  ),
                ),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('Write about it'),
              ),
              TextButton(
                onPressed: () => showPromptWhySheet(
                  context,
                  prompt: prompt,
                  decision: decision,
                ),
                child: const Text('Why?'),
              ),
              if (decision.prompts.length > 1)
                TextButton(
                  onPressed: () => ref
                      .read(selectedPromptProvider.notifier)
                      .next(decision.prompts, prompt),
                  child: const Text('Another prompt'),
                ),
            ],
          ),
          const Divider(height: 24),
          _FeedbackRow(prompt: prompt, feedback: feedback),
        ],
      ),
    );
  }
}

class _FeedbackRow extends ConsumerStatefulWidget {
  const _FeedbackRow({required this.prompt, required this.feedback});

  final ReflectivePrompt prompt;
  final PromptFeedback? feedback;

  @override
  ConsumerState<_FeedbackRow> createState() => _FeedbackRowState();
}

class _FeedbackRowState extends ConsumerState<_FeedbackRow> {
  /// Shown at once, before the stored feedback streams back.
  PromptFeedback? _pending;
  String? _message;

  @override
  void didUpdateWidget(_FeedbackRow old) {
    super.didUpdateWidget(old);
    if (old.prompt.key != widget.prompt.key) {
      _pending = null;
      _message = null;
    }
  }

  Future<void> _give(PromptFeedback feedback) async {
    setState(() {
      _pending = feedback;
      _message = null;
    });
    try {
      final outcome = await recordPromptFeedback(ref, widget.prompt, feedback);
      if (!mounted) return;
      setState(
        () => _message = outcome == SaveOutcome.synced
            ? 'Thanks for the feedback.'
            : 'Feedback saved offline · will sync',
      );
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _pending = null;
        _message = 'Couldn\'t save your feedback. Try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = _pending ?? widget.feedback;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text('Was this helpful?', style: textTheme.bodyMedium),
            ),
            IconButton(
              tooltip: 'Helpful',
              isSelected: current == PromptFeedback.helpful,
              onPressed: () => _give(PromptFeedback.helpful),
              icon: const Icon(Icons.thumb_up_outlined),
              selectedIcon: const Icon(
                Icons.thumb_up_rounded,
                color: AppTheme.mint,
              ),
            ),
            IconButton(
              tooltip: 'Not helpful',
              isSelected: current == PromptFeedback.notHelpful,
              onPressed: () => _give(PromptFeedback.notHelpful),
              icon: const Icon(Icons.thumb_down_outlined),
              selectedIcon: const Icon(
                Icons.thumb_down_rounded,
                color: AppTheme.warning,
              ),
            ),
          ],
        ),
        if (_message != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _message!,
              style: textTheme.bodySmall?.copyWith(
                color: AppTheme.secondaryText,
              ),
            ),
          ),
      ],
    );
  }
}

class _Label extends StatelessWidget {
  const _Label({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color),
      ),
    );
  }
}

class _PromptsOff extends StatelessWidget {
  const _PromptsOff({required this.onTurnOn});

  final VoidCallback onTurnOn;

  @override
  Widget build(BuildContext context) {
    return _Shell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Reflective prompts are off',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'You can turn them on here or in Privacy & Data.',
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppTheme.secondaryText),
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: onTurnOn, child: const Text('Turn on')),
        ],
      ),
    );
  }
}

/// Shown instead of a prompt when today's note matches the crisis phrase
/// list. Nothing is generated and nothing leaves the device.
class _CrisisPause extends StatelessWidget {
  const _CrisisPause();

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return _Shell(
      color: AppTheme.crisisSurface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Today\'s prompt is paused', style: textTheme.titleMedium),
          const SizedBox(height: 6),
          const Text(
            'Your note mentioned something that sounds really hard. You '
            'don\'t have to handle it alone. Support is available right now, '
            'any time of day.',
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => Navigator.of(context).pushNamed(AppRoutes.crisis),
            icon: const Icon(Icons.support_agent_rounded),
            label: const Text('See support options'),
          ),
        ],
      ),
    );
  }
}

/// "Why am I seeing this?": basis, confidence, method and controls.
Future<void> showPromptWhySheet(
  BuildContext context, {
  required ReflectivePrompt prompt,
  required PromptDecision decision,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _WhySheet(prompt: prompt, decision: decision),
  );
}

class _WhySheet extends ConsumerWidget {
  const _WhySheet({required this.prompt, required this.decision});

  final ReflectivePrompt prompt;
  final PromptDecision decision;

  String get _confidenceText => switch (prompt.confidence) {
    PromptConfidence.high =>
      'High: seen on 5 or more days, with a clear difference from your '
          'other days.',
    PromptConfidence.medium =>
      'Medium: seen on at least 3 days. Treat it as a hint, not a finding.',
    _ =>
      prompt.pattern == PromptPattern.steady
          ? 'No pattern stood out, so this is a neutral question.'
          : 'This is a general question. It is not based on your data.',
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final notEnough = decision.abstainReason == AbstainReason.notEnoughCheckIns;
    Widget section(String title, String body) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: textTheme.titleSmall),
          const SizedBox(height: 4),
          Text(
            body,
            style: textTheme.bodyMedium?.copyWith(
              color: AppTheme.secondaryText,
            ),
          ),
        ],
      ),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              'Why am I seeing this?',
              style: textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 16),
          section(
            'What it\'s based on',
            notEnough
                ? 'You have ${decision.progress} in the last '
                      '${ReflectivePromptEngine.windowDays} days. A personal '
                      'prompt needs ${PromptDecision.requiredCheckIns}, so '
                      'this is a general question for now.'
                : prompt.basis,
          ),
          section('Confidence', _confidenceText),
          if (decision.skippedCheckIns > 0)
            section(
              'Skipped data',
              '${decision.skippedCheckIns} check-in(s) were left out because '
                  'their score or date was invalid.',
            ),
          section(
            'How it works',
            'Mental Zen looks only at your mood scores and tags from the '
                'last ${ReflectivePromptEngine.windowDays} days, on this '
                'device. It never reads your journal or notes for this. It is '
                'a simple rule-based pattern finder, not a trained model, and '
                'a pattern is not a cause, so it only asks.',
          ),
          section(
            'Not a diagnosis',
            'Prompts are for reflection only. If you are struggling, crisis '
                'support is on the Today screen.',
          ),
          OutlinedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              await setPromptsEnabled(ref, enabled: false);
            },
            child: const Text('Turn off reflective prompts'),
          ),
        ],
      ),
    );
  }
}
