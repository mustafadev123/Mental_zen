import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/reflective_prompt.dart';
import '../../../domain/repositories/save_outcome.dart';
import '../application/prompt_providers.dart';

/// "Was this helpful?" with Helpful / Not helpful buttons. Records the
/// choice as an insight; shown on Today and on the insight detail.
class PromptFeedbackRow extends ConsumerStatefulWidget {
  const PromptFeedbackRow({
    super.key,
    required this.prompt,
    required this.feedback,
  });

  final ReflectivePrompt prompt;
  final PromptFeedback? feedback;

  @override
  ConsumerState<PromptFeedbackRow> createState() => _PromptFeedbackRowState();
}

class _PromptFeedbackRowState extends ConsumerState<PromptFeedbackRow> {
  /// Shown at once, before the stored feedback streams back.
  PromptFeedback? _pending;
  String? _message;

  @override
  void didUpdateWidget(PromptFeedbackRow old) {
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
