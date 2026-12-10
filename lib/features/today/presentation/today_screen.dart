import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/repository_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../domain/models/mood_check_in.dart';
import '../../../domain/models/mood_scale.dart';
import '../application/prompt_providers.dart';
import '../../mood/presentation/mood_check_in_sheet.dart';
import '../../mood/presentation/mood_style.dart';
import '../../resources/presentation/crisis_support_card.dart';
import 'reflective_prompt_card.dart';

/// Screen 2: Today. Start screen after sign-in: greeting, the daily mood
/// check-in card, the current streak, today's reflective prompt with "Why?"
/// and a crisis-support shortcut.
class TodayScreen extends ConsumerWidget {
  const TodayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(clockProvider).now();
    final name = ref.watch(authStateProvider).value?.displayName?.trim();
    final firstName = (name == null || name.isEmpty)
        ? null
        : name.split(RegExp(r'\s+')).first;
    final streak = ref.watch(streakProvider);
    final textTheme = Theme.of(context).textTheme;

    return ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(
              firstName == null
                  ? _greeting(now)
                  : '${_greeting(now)}, $firstName',
              style: textTheme.headlineSmall,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            DateFormat('EEEE, MMMM d').format(now),
            style: textTheme.bodyMedium?.copyWith(
              color: AppTheme.secondaryText,
            ),
          ),
          if (streak > 0) ...[
            const SizedBox(height: 10),
            Semantics(
              label: 'Check-in streak: $streak ${streak == 1 ? 'day' : 'days'}',
              excludeSemantics: true,
              child: Row(
                children: [
                  const Icon(
                    Icons.local_fire_department_outlined,
                    size: 18,
                    color: AppTheme.mint,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      streak >= 90
                          ? '90+ day check-in streak'
                          : '$streak-day check-in streak',
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppTheme.mint,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          const MoodCheckInCard(),
          const SizedBox(height: 16),
          const ReflectivePromptCard(),
          const SizedBox(height: 16),
          CrisisSupportCard(
            onOpen: () => Navigator.of(context).pushNamed(AppRoutes.crisis),
          ),
        ],
      ),
    );
  }

  static String _greeting(DateTime now) {
    if (now.hour >= 5 && now.hour < 12) return 'Good morning';
    if (now.hour >= 12 && now.hour < 17) return 'Good afternoon';
    return 'Good evening';
  }
}

/// The Today mood card: tap a mood to open the check-in sheet, or edit the
/// day's existing check-in.
class MoodCheckInCard extends ConsumerWidget {
  const MoodCheckInCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final today = ref.watch(todayCheckInProvider);
    final streak = ref.watch(streakProvider);
    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    final Widget body = today.when(
      skipLoadingOnReload: true,
      loading: () => const _Loading(key: ValueKey('loading')),
      error: (_, _) => _LoadError(
        key: const ValueKey('error'),
        onRetry: () => ref.invalidate(todayCheckInProvider),
      ),
      data: (saved) => saved == null
          ? _NotCheckedIn(
              key: const ValueKey('empty'),
              streak: streak,
              onMood: (score) =>
                  showMoodCheckInSheet(context, initialScore: score),
            )
          : _CheckedIn(
              key: const ValueKey('checked-in'),
              checkIn: saved,
              onEdit: () => showMoodCheckInSheet(context, existing: saved),
            ),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        // Reduced motion: no transition at all. (AnimatedSize must not be
        // given a zero duration, so it is left out instead.)
        child: reduceMotion
            ? body
            : AnimatedSize(
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeOutCubic,
                alignment: Alignment.topCenter,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: body,
                ),
              ),
      ),
    );
  }
}

class _Loading extends StatelessWidget {
  const _Loading({super.key});

  @override
  Widget build(BuildContext context) {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 12),
          Text('Loading today\'s check-in…'),
        ],
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({super.key, required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Couldn\'t load today\'s check-in.'),
        const SizedBox(height: 12),
        OutlinedButton(onPressed: onRetry, child: const Text('Retry loading')),
      ],
    );
  }
}

class _NotCheckedIn extends StatelessWidget {
  const _NotCheckedIn({super.key, required this.streak, required this.onMood});

  final int streak;
  final ValueChanged<int> onMood;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('How are you feeling today?', style: textTheme.titleLarge),
        const SizedBox(height: 4),
        Text(
          streak > 0
              ? 'Check in to keep your streak going'
              : 'Check in to start your streak',
          style: textTheme.bodyMedium?.copyWith(color: AppTheme.secondaryText),
        ),
        const SizedBox(height: 16),
        MoodScaleRow(selected: null, onSelected: onMood, compact: true),
      ],
    );
  }
}

class _CheckedIn extends StatelessWidget {
  const _CheckedIn({super.key, required this.checkIn, required this.onEdit});

  final MoodCheckIn checkIn;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final color = MoodStyle.color(checkIn.score);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          label:
              'Today\'s check-in: ${MoodScale.semantics(checkIn.score)}'
              '${checkIn.syncPending ? '. Saved offline, will sync' : ''}',
          excludeSemantics: true,
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: color.withValues(alpha: 0.18),
                ),
                child: Icon(MoodStyle.icon(checkIn.score), color: color),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Feeling ${MoodScale.label(checkIn.score).toLowerCase()}',
                      style: textTheme.titleLarge,
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(
                          checkIn.syncPending
                              ? Icons.cloud_upload_outlined
                              : Icons.check_circle_outline_rounded,
                          size: 16,
                          color: checkIn.syncPending
                              ? AppTheme.warning
                              : AppTheme.mint,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            checkIn.syncPending
                                ? 'Saved offline · will sync'
                                : 'Checked in today',
                            style: textTheme.bodySmall?.copyWith(
                              color: AppTheme.secondaryText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (checkIn.tags.isNotEmpty) ...[
          const SizedBox(height: 14),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final tag in checkIn.tags)
                Chip(label: Text(tag), visualDensity: VisualDensity.compact),
            ],
          ),
        ],
        const SizedBox(height: 14),
        OutlinedButton.icon(
          onPressed: onEdit,
          icon: const Icon(Icons.edit_outlined, size: 18),
          label: const Text('Edit check-in'),
        ),
      ],
    );
  }
}
