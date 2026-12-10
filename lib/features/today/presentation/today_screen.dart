import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../data/repositories/shared_preferences_mood_repository.dart';
import '../../../domain/models/mood_check_in.dart';
import '../../../domain/services/mood_validator.dart';
import '../../resources/presentation/crisis_support_card.dart';

/// Screen 2: Today. Start screen after sign-in.
class TodayScreen extends StatefulWidget {
  const TodayScreen({super.key});

  @override
  State<TodayScreen> createState() => _TodayScreenState();
}

class _TodayScreenState extends State<TodayScreen> {
  int _score = 3;
  final _noteController = TextEditingController();
  final _tags = <String>{};
  final _tagOptions = const ['sleep', 'work', 'family', 'exercise', 'studies'];
  String? _message;
  bool _loading = true;
  SharedPreferencesMoodRepository? _repository;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final repository = SharedPreferencesMoodRepository(
      SharedPreferencesAsync(),
    );
    final saved = await repository.getByDate(
      MoodValidator.dateId(DateTime.now()),
    );
    if (!mounted) return;
    setState(() {
      _repository = repository;
      _loading = false;
      if (saved != null) {
        _score = saved.score;
        _noteController.text = saved.note ?? '';
        _tags
          ..clear()
          ..addAll(saved.tags);
      }
    });
  }

  Future<void> _save() async {
    final now = DateTime.now();
    final checkIn = MoodCheckIn(
      score: _score,
      localDate: MoodValidator.dateId(now),
      utcTimestamp: now.toUtc(),
      timezone: 'Local',
      tags: _tags.toList(),
      note: _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
    );
    final error = MoodValidator.validate(checkIn);
    if (error != null) {
      setState(() => _message = error);
      return;
    }
    await _repository?.save(checkIn);
    if (!mounted) return;
    setState(() => _message = 'Today\'s mood check-in saved.');
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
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
            maxLength: 280,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Optional private note',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _save,
            child: const Text('Save today\'s check-in'),
          ),
          if (_message != null) ...[
            const SizedBox(height: 12),
            Text(_message!, textAlign: TextAlign.center),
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
