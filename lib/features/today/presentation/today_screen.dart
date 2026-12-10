import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/repository_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../domain/models/mood_check_in.dart';
import '../../../domain/repositories/save_outcome.dart';
import '../../../domain/services/mood_validator.dart';
import '../../auth/application/auth_providers.dart';
import '../../resources/presentation/crisis_support_card.dart';

/// Screen 2: Today. Start screen after sign-in.
class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});

  @override
  ConsumerState<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends ConsumerState<TodayScreen> {
  int _score = 3;
  final _noteController = TextEditingController();
  final _tags = <String>{};
  final _tagOptions = const ['sleep', 'work', 'family', 'exercise', 'studies'];
  String? _message;
  bool _isError = false;
  bool _saving = false;
  bool _seeded = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  void _seed(MoodCheckIn? saved) {
    if (_seeded) return;
    _seeded = true;
    if (saved == null) return;
    _score = saved.score;
    _noteController.text = saved.note ?? '';
    _tags
      ..clear()
      ..addAll(saved.tags);
  }

  Future<void> _save() async {
    final now = ref.read(clockProvider).now();
    final note = _noteController.text.trim();
    final checkIn = MoodCheckIn(
      score: _score,
      localDate: ref.read(todayIdProvider),
      utcTimestamp: now.toUtc(),
      timezone: await ref.read(timezoneSourceProvider).currentIana(),
      tags: _tags.toList(),
      note: note.isEmpty ? null : note,
    );
    final error = MoodValidator.validate(checkIn, today: now);
    if (error != null) {
      setState(() {
        _message = error;
        _isError = true;
      });
      return;
    }
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      final outcome = await ref.read(moodRepositoryProvider).save(checkIn);
      if (!mounted) return;
      setState(() {
        _isError = false;
        _message = outcome == SaveOutcome.synced
            ? 'Checked in for today.'
            : 'Saved offline · will sync';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isError = true;
        _message = 'Couldn\'t save your check-in. Your selection is kept.';
      });
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = ref.watch(todayCheckInProvider);
    return today.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (_, _) => Center(
        child: FilledButton(
          onPressed: () => ref.invalidate(todayCheckInProvider),
          child: const Text('Retry loading'),
        ),
      ),
      data: (saved) {
        _seed(saved);
        return _buildForm(context);
      },
    );
  }

  Widget _buildForm(BuildContext context) {
    return ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'How are you feeling today?',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: List.generate(5, (index) {
              final score = index + 1;
              return ChoiceChip(
                selected: _score == score,
                label: Text('$score'),
                onSelected: (_) => setState(() => _score = score),
              );
            }),
          ),
          const SizedBox(height: 20),
          Text('Tags', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final tag in _tagOptions)
                FilterChip(
                  label: Text(tag),
                  selected: _tags.contains(tag),
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        if (_tags.length < 5) _tags.add(tag);
                      } else {
                        _tags.remove(tag);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _noteController,
            maxLength: MoodValidator.maxNoteLength,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Optional private note',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: Text(
              _isError && _message != null ? 'Retry' : 'Save check-in',
            ),
          ),
          if (_message != null) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                _message!,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: _isError ? AppTheme.error : AppTheme.mint,
                ),
              ),
            ),
          ],
          const SizedBox(height: 20),
          CrisisSupportCard(
            onOpen: () => Navigator.of(context).pushNamed(AppRoutes.crisis),
          ),
        ],
      ),
    );
  }
}
