import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/repository_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';
import '../../../domain/models/mood_scale.dart';
import '../../../domain/models/reflective_prompt.dart';
import '../../../domain/services/mood_trends.dart';
import '../../mood/presentation/mood_check_in_sheet.dart';
import '../../mood/presentation/mood_style.dart';
import '../../today/application/prompt_providers.dart';
import 'insight_card.dart';
import 'mood_chart.dart';
import 'wellness_section.dart';

/// Screen 5: Insights. Week/Month toggle, a mood chart with gaps, mood by
/// tag with sample counts, and pattern insights. A trend is shown only with
/// at least 7 check-ins in the window; every card states its sample size and
/// that it is not a diagnosis. In landscape the chart sits beside the tags.
class InsightsScreen extends ConsumerStatefulWidget {
  const InsightsScreen({super.key});

  @override
  ConsumerState<InsightsScreen> createState() => _InsightsScreenState();
}

class _InsightsScreenState extends ConsumerState<InsightsScreen> {
  TrendRange _range = TrendRange.week;

  Future<void> _refresh() async {
    try {
      ref.invalidate(recentCheckInsProvider);
      await ref.read(recentCheckInsProvider.future);
    } catch (_) {
      // The error state offers Retry.
    }
  }

  @override
  Widget build(BuildContext context) {
    final recent = ref.watch(recentCheckInsProvider);
    final now = ref.watch(clockProvider).now();
    final size = MediaQuery.sizeOf(context);
    final wide =
        size.width >= 720 ||
        (MediaQuery.orientationOf(context) == Orientation.landscape &&
            size.width >= 560);
    final textTheme = Theme.of(context).textTheme;

    return ResponsivePage(
      maxWidth: wide ? 1100 : 760,
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text('Insights', style: textTheme.headlineSmall),
                ),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<TrendRange>(
            segments: [
              for (final range in TrendRange.values)
                ButtonSegment(value: range, label: Text(range.label)),
            ],
            selected: {_range},
            showSelectedIcon: false,
            onSelectionChanged: (selection) =>
                setState(() => _range = selection.first),
          ),
          const SizedBox(height: 16),
          ...recent.when(
            skipLoadingOnReload: true,
            loading: () => const [
              Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Loading your trends…'),
                  ],
                ),
              ),
            ],
            error: (_, _) => [
              StatusCard(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn\'t load your trends',
                body: 'Check your connection and try again.',
                action: OutlinedButton(
                  onPressed: () => ref.invalidate(recentCheckInsProvider),
                  child: const Text('Retry'),
                ),
              ),
            ],
            data: (checkIns) {
              final trend = MoodTrends.compute(checkIns, now, _range);
              return [
                if (!trend.sufficient)
                  _NotEnoughData(trend: trend)
                else if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: _ChartCard(trend: trend)),
                      const SizedBox(width: 16),
                      Expanded(flex: 2, child: _TagCard(trend: trend)),
                    ],
                  )
                else ...[
                  _ChartCard(trend: trend),
                  const SizedBox(height: 16),
                  _TagCard(trend: trend),
                ],
                if (trend.skipped > 0) ...[
                  const SizedBox(height: 8),
                  Text(
                    '${trend.skipped} check-in(s) with invalid data were '
                    'left out.',
                    style: textTheme.bodySmall,
                  ),
                ],
                const SizedBox(height: 24),
                const _PatternsSection(),
                const SizedBox(height: 28),
                const WellnessInsightsSection(),
              ];
            },
          ),
        ],
      ),
    );
  }
}

class _NotEnoughData extends ConsumerWidget {
  const _NotEnoughData({required this.trend});

  final MoodTrend trend;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final checkedInToday = ref.watch(todayCheckInProvider).value != null;
    final period = trend.range == TrendRange.week
        ? 'this week'
        : 'the last 30 days';
    return StatusCard(
      icon: Icons.insights_outlined,
      title: 'Not enough data yet (${trend.progress})',
      body:
          'Trends appear once you have ${MoodTrends.minCheckIns} check-ins '
          'in $period, so a few days can\'t mislead. Missing days show as '
          'gaps, never as zeros.',
      action: checkedInToday
          ? null
          : FilledButton(
              onPressed: () => showMoodCheckInSheet(context),
              child: const Text('Check in'),
            ),
    );
  }
}

class _Footer extends StatelessWidget {
  const _Footer(this.sample);

  final String sample;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Text(
        '$sample · $notADiagnosis',
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(color: AppTheme.secondaryText),
      ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.trend});

  final MoodTrend trend;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final average = trend.average!;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              trend.range == TrendRange.week
                  ? 'Mood this week'
                  : 'Mood over 30 days',
              style: textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              'Average ${average.toStringAsFixed(1)} '
              '(${MoodScale.label(average.round())}) · '
              '${trend.checkIns} of ${trend.days.length} days checked in'
              '${trend.missingDays == 0 ? '' : ' · ${trend.missingDays} missing'}',
              style: textTheme.bodySmall?.copyWith(
                color: AppTheme.secondaryText,
              ),
            ),
            const SizedBox(height: 16),
            MoodChart(trend: trend),
            _Footer('n = ${trend.checkIns} check-ins'),
          ],
        ),
      ),
    );
  }
}

class _TagCard extends StatelessWidget {
  const _TagCard({required this.trend});

  final MoodTrend trend;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Mood by tag', style: textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Average mood on days with each tag, compared with your '
              'average of ${trend.average!.toStringAsFixed(1)}.',
              style: textTheme.bodySmall?.copyWith(
                color: AppTheme.secondaryText,
              ),
            ),
            const SizedBox(height: 12),
            if (trend.byTag.isEmpty)
              const Text(
                'No tags in this period. Add tags when you check in to see '
                'them here.',
              )
            else
              for (final tag in trend.byTag) _TagRow(tag: tag),
            const _Footer('n = days with each tag'),
          ],
        ),
      ),
    );
  }
}

class _TagRow extends StatelessWidget {
  const _TagRow({required this.tag});

  final TagMood tag;

  String get _comparison {
    if (tag.smallSample) return 'Too few days to compare';
    final diff = tag.difference;
    if (diff.abs() < 0.25) return 'About the same as your average';
    return '${diff.abs().toStringAsFixed(1)} '
        '${diff < 0 ? 'lower' : 'higher'} than your average';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final average = tag.average;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Semantics(
        label:
            '${tag.tag}: average ${average.toStringAsFixed(1)} on '
            '${tag.days} ${tag.days == 1 ? 'day' : 'days'}. $_comparison.',
        excludeSemantics: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 8,
              children: [
                Text(tag.tag, style: textTheme.bodyLarge),
                Text(
                  '${average.toStringAsFixed(1)} · n = ${tag.days}',
                  style: textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: (average - 1) / 4,
                minHeight: 8,
                color: MoodStyle.color(average.round()),
                backgroundColor: AppTheme.surfaceHigh,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _comparison,
              style: textTheme.bodySmall?.copyWith(
                color: AppTheme.secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pattern insights from the reflective prompt engine (last 14 days).
class _PatternsSection extends ConsumerWidget {
  const _PatternsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = Theme.of(context).textTheme;
    final decision = ref.watch(promptDecisionProvider).value;
    if (decision == null) return const SizedBox.shrink();
    final patterns = decision.prompts.where((p) => p.isPersonal).toList();
    final String? message = switch (decision.abstainReason) {
      AbstainReason.notEnoughCheckIns =>
        'Patterns appear after ${PromptDecision.requiredCheckIns} check-ins '
            'in 14 days (${decision.progress}).',
      AbstainReason.crisis => 'Patterns are paused today.',
      _ when patterns.isEmpty => 'No patterns stand out in the last 14 days.',
      _ => null,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text('Patterns', style: textTheme.titleLarge),
        ),
        const SizedBox(height: 4),
        Text(
          'Based on your mood scores and tags from the last 14 days. A '
          'pattern is not a cause.',
          style: textTheme.bodySmall?.copyWith(color: AppTheme.secondaryText),
        ),
        const SizedBox(height: 12),
        if (message != null)
          Text(message)
        else
          for (final prompt in patterns)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: InsightCard(
                prompt: prompt,
                onOpen: () => Navigator.of(context)
                    .pushNamed(AppRoutes.insightDetail, arguments: prompt.key),
              ),
            ),
      ],
    );
  }
}
