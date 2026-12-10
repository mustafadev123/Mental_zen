import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/repository_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/models/mood_check_in.dart';
import '../../../domain/models/mood_scale.dart';
import '../../../domain/repositories/save_outcome.dart';
import '../../../domain/services/crisis_safety.dart';
import '../../../domain/services/mood_validator.dart';
import '../../../domain/services/tag_rules.dart';
import '../../auth/application/auth_providers.dart';
import '../../resources/presentation/crisis_support_card.dart';
import 'mood_style.dart';

/// Opens Screen 3, the Mood Check-in sheet. Passing [existing] edits today's
/// check-in; [initialScore] preselects the mood tapped on the Today card.
/// Resolves to the save outcome, or null if the sheet was dismissed.
Future<SaveOutcome?> showMoodCheckInSheet(
  BuildContext context, {
  MoodCheckIn? existing,
  int? initialScore,
}) {
  return showModalBottomSheet<SaveOutcome>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) =>
        MoodCheckInSheet(existing: existing, initialScore: initialScore),
  );
}

/// Suggested tags; users can add their own (1–20 characters, at most 5).
const List<String> suggestedMoodTags = [
  'sleep',
  'studies',
  'exams',
  'work',
  'family',
  'friends',
  'exercise',
];

enum _Phase { editing, saving, failed, done }

class MoodCheckInSheet extends ConsumerStatefulWidget {
  const MoodCheckInSheet({super.key, this.existing, this.initialScore});

  final MoodCheckIn? existing;
  final int? initialScore;

  @override
  ConsumerState<MoodCheckInSheet> createState() => _MoodCheckInSheetState();
}

class _MoodCheckInSheetState extends ConsumerState<MoodCheckInSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _completion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  final _noteController = TextEditingController();
  final _tagController = TextEditingController();

  int? _score;
  final List<String> _tags = [];
  _Phase _phase = _Phase.editing;
  SaveOutcome? _outcome;
  String? _error;
  String? _tagError;
  bool _crisisNote = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _score = widget.initialScore ?? existing?.score;
    if (existing != null) {
      _tags.addAll(existing.tags);
      _noteController.text = existing.note ?? '';
    }
  }

  @override
  void dispose() {
    _completion.dispose();
    _noteController.dispose();
    _tagController.dispose();
    super.dispose();
  }

  bool get _isEdit => widget.existing != null;

  void _toggleTag(String tag) {
    setState(() {
      _tagError = null;
      if (_tags.contains(tag)) {
        _tags.remove(tag);
      } else if (_tags.length >= TagRules.maxTags) {
        _tagError = 'Choose no more than five tags.';
      } else {
        _tags.add(tag);
      }
    });
  }

  void _addCustomTag() {
    final tag = TagRules.normalize(_tagController.text);
    if (tag.isEmpty) return;
    final error = _tags.contains(tag)
        ? null
        : TagRules.validate([..._tags, tag]);
    setState(() {
      _tagError = error;
      if (error == null && !_tags.contains(tag)) _tags.add(tag);
    });
    if (error == null) _tagController.clear();
  }

  Future<void> _save() async {
    final score = _score;
    if (score == null || _phase == _Phase.saving) return;
    final clock = ref.read(clockProvider);
    final repository = ref.read(moodRepositoryProvider);
    final String localDate =
        widget.existing?.localDate ?? ref.read<String>(todayIdProvider);
    final note = _noteController.text.trim();

    setState(() {
      _phase = _Phase.saving;
      _error = null;
    });
    try {
      final now = clock.now();
      final checkIn = MoodCheckIn(
        score: score,
        localDate: localDate,
        utcTimestamp: now.toUtc(),
        timezone: await ref.read(timezoneSourceProvider).currentIana(),
        tags: List.of(_tags),
        note: note.isEmpty ? null : note,
      );
      final invalid = MoodValidator.validate(checkIn, today: now);
      if (invalid != null) {
        if (!mounted) return;
        setState(() {
          _phase = _Phase.editing;
          _error = invalid;
        });
        return;
      }
      final outcome = await repository.save(checkIn);
      if (!mounted) return;
      setState(() {
        _phase = _Phase.done;
        _outcome = outcome;
        _crisisNote = CrisisSafety.containsCrisisPhrase(note);
      });
      if (MediaQuery.disableAnimationsOf(context)) {
        _completion.value = 1;
      } else {
        _completion.forward(from: 0);
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.failed;
        _error = 'Couldn\'t save your check-in. Your selection is kept.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: _phase == _Phase.done ? _buildDone() : _buildForm(),
          ),
        ),
      ),
    );
  }

  Widget _buildForm() {
    final textTheme = Theme.of(context).textTheme;
    final saving = _phase == _Phase.saving;
    final extraTags = _tags.where((t) => !suggestedMoodTags.contains(t));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            _isEdit ? 'Update today\'s check-in' : 'How are you feeling?',
            style: textTheme.headlineSmall,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'One check-in per day. Saving again updates it.',
          style: textTheme.bodyMedium?.copyWith(color: AppTheme.secondaryText),
        ),
        const SizedBox(height: 20),
        MoodScaleRow(
          selected: _score,
          onSelected: saving ? null : (s) => setState(() => _score = s),
        ),
        const SizedBox(height: 24),
        Text('Tags (optional)', style: textTheme.titleSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in [...suggestedMoodTags, ...extraTags])
              FilterChip(
                label: Text(tag),
                selected: _tags.contains(tag),
                onSelected: saving ? null : (_) => _toggleTag(tag),
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _tagController,
          enabled: !saving,
          maxLength: TagRules.maxLength,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _addCustomTag(),
          decoration: InputDecoration(
            labelText: 'Add your own tag',
            counterText: '',
            errorText: _tagError,
            suffixIcon: IconButton(
              tooltip: 'Add tag',
              icon: const Icon(Icons.add_rounded),
              onPressed: saving ? null : _addCustomTag,
            ),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _noteController,
          enabled: !saving,
          maxLength: MoodValidator.maxNoteLength,
          maxLines: 3,
          minLines: 2,
          decoration: const InputDecoration(
            labelText: 'Short note (optional, private)',
            helperText: 'Encrypted on this device before it is stored.',
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[
          Semantics(
            liveRegion: true,
            child: Text(
              _error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.error),
            ),
          ),
          const SizedBox(height: 12),
        ],
        FilledButton(
          onPressed: _score == null || saving ? null : _save,
          child: saving
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    semanticsLabel: 'Saving check-in',
                  ),
                )
              : Text(_phase == _Phase.failed ? 'Retry' : 'Save check-in'),
        ),
        if (_score == null) ...[
          const SizedBox(height: 8),
          Text(
            'Choose a mood to save.',
            textAlign: TextAlign.center,
            style: textTheme.bodySmall?.copyWith(color: AppTheme.secondaryText),
          ),
        ],
      ],
    );
  }

  Widget _buildDone() {
    final textTheme = Theme.of(context).textTheme;
    final score = _score!;
    final offline = _outcome == SaveOutcome.pendingSync;
    final fade = CurvedAnimation(
      parent: _completion,
      curve: const Interval(0.45, 1, curve: Curves.easeOut),
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        Center(
          child: CheckInCompleteMark(
            animation: _completion,
            color: MoodStyle.color(score),
          ),
        ),
        const SizedBox(height: 20),
        FadeTransition(
          opacity: fade,
          child: Semantics(
            liveRegion: true,
            child: Column(
              children: [
                Text(
                  _isEdit ? 'Check-in updated' : 'Checked in for today',
                  textAlign: TextAlign.center,
                  style: textTheme.titleLarge,
                ),
                const SizedBox(height: 6),
                Text(
                  offline
                      ? 'Saved offline · will sync'
                      : 'Feeling ${MoodScale.label(score).toLowerCase()}. '
                            'Take a breath. You showed up for yourself.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodyMedium?.copyWith(
                    color: offline ? AppTheme.warning : AppTheme.secondaryText,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_crisisNote) ...[
          const SizedBox(height: 20),
          CrisisSupportCard(
            onOpen: () => Navigator.of(context)
              ..pop(_outcome)
              ..pushNamed(AppRoutes.crisis),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_outcome),
          child: const Text('Done'),
        ),
      ],
    );
  }
}

/// Completion moment: a ring draws around the mood colour, the circle
/// settles in and a check fades in. Driven by an explicit controller owned
/// (and disposed) by the sheet.
class CheckInCompleteMark extends StatelessWidget {
  const CheckInCompleteMark({
    super.key,
    required this.animation,
    required this.color,
    this.size = 96,
  });

  final Animation<double> animation;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final ring = CurvedAnimation(
      parent: animation,
      curve: const Interval(0, 0.7, curve: Curves.easeInOutCubic),
    );
    final settle = CurvedAnimation(
      parent: animation,
      curve: const Interval(0, 0.6, curve: Curves.easeOutBack),
    );
    final check = CurvedAnimation(
      parent: animation,
      curve: const Interval(0.5, 1, curve: Curves.easeOut),
    );
    return Semantics(
      label: 'Check-in saved',
      child: SizedBox.square(
        dimension: size,
        child: AnimatedBuilder(
          animation: animation,
          builder: (context, _) => CustomPaint(
            painter: _RingPainter(progress: ring.value, color: color),
            child: Center(
              child: Transform.scale(
                scale: 0.6 + 0.4 * settle.value,
                child: Container(
                  width: size * 0.7,
                  height: size * 0.7,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.18),
                  ),
                  child: Opacity(
                    opacity: check.value,
                    child: Icon(
                      Icons.check_rounded,
                      color: color,
                      size: size * 0.4,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..color = color;
    canvas.drawArc(
      rect.deflate(2),
      -math.pi / 2,
      2 * math.pi * progress,
      false,
      paint,
    );
  }

  @override
  bool shouldRepaint(_RingPainter old) =>
      old.progress != progress || old.color != color;
}
