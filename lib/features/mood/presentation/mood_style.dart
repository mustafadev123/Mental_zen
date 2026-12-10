import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/mood_scale.dart';

/// Icon and colour for each mood level. Always shown together with the
/// [MoodScale] label, so colour is never the only cue.
abstract final class MoodStyle {
  static IconData icon(int score) => switch (score) {
    1 => Icons.sentiment_very_dissatisfied_rounded,
    2 => Icons.sentiment_dissatisfied_rounded,
    3 => Icons.sentiment_neutral_rounded,
    4 => Icons.sentiment_satisfied_rounded,
    _ => Icons.sentiment_very_satisfied_rounded,
  };

  /// All five colours keep at least 4.5:1 contrast on the wireframe surfaces.
  static Color color(int score) => switch (score) {
    1 => AppTheme.error,
    2 => AppTheme.warning,
    3 => const Color(0xFFC9CEDA),
    4 => AppTheme.periwinkle,
    _ => AppTheme.mint,
  };
}

/// One selectable mood level. Selection animates implicitly with an
/// [AnimatedContainer]; with reduced motion the change is instant.
class MoodOptionTile extends StatelessWidget {
  const MoodOptionTile({
    super.key,
    required this.score,
    required this.selected,
    required this.onTap,
    this.compact = false,
  });

  final int score;
  final bool selected;
  final VoidCallback? onTap;

  /// Smaller variant for the Today card.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = MoodStyle.color(score);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    return Semantics(
      button: true,
      selected: selected,
      label: MoodScale.semantics(score),
      excludeSemantics: true,
      child: InkWell(
        key: ValueKey('mood-$score'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: reduceMotion
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          constraints: const BoxConstraints(minHeight: 48),
          padding: EdgeInsets.symmetric(
            vertical: compact ? 10 : (selected ? 16 : 12),
            horizontal: 4,
          ),
          decoration: BoxDecoration(
            color: selected
                ? color.withValues(alpha: 0.18)
                : AppTheme.surfaceHigh,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? color : AppTheme.outline,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                MoodStyle.icon(score),
                color: selected ? color : AppTheme.secondaryText,
                size: compact ? 26 : 30,
              ),
              const SizedBox(height: 6),
              Text(
                MoodScale.label(score),
                textAlign: TextAlign.center,
                maxLines: 2,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected
                      ? AppTheme.primaryText
                      : AppTheme.secondaryText,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The five levels in a row.
class MoodScaleRow extends StatelessWidget {
  const MoodScaleRow({
    super.key,
    required this.selected,
    required this.onSelected,
    this.compact = false,
  });

  final int? selected;
  final ValueChanged<int>? onSelected;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final score in MoodScale.scores) ...[
          if (score != MoodScale.min) const SizedBox(width: 8),
          Expanded(
            child: MoodOptionTile(
              score: score,
              selected: selected == score,
              compact: compact,
              onTap: onSelected == null ? null : () => onSelected!(score),
            ),
          ),
        ],
      ],
    );
  }
}

/// Small coloured dot for a day's mood, with its label for screen readers.
class MoodDot extends StatelessWidget {
  const MoodDot({super.key, required this.score, this.size = 10});

  final int score;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Mood: ${MoodScale.label(score)}',
      excludeSemantics: true,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: MoodStyle.color(score),
          shape: BoxShape.circle,
        ),
      ),
    );
  }
}
