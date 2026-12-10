import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/models/mood_scale.dart';
import '../../../domain/services/mood_trends.dart';
import '../../mood/presentation/mood_style.dart';

/// Daily mood line for the window. A day without a check-in breaks the
/// line (a gap), it is never drawn as zero. Screen readers get a summary,
/// and "Daily values" lists every day as text.
class MoodChart extends StatelessWidget {
  const MoodChart({super.key, required this.trend, this.height = 200});

  final MoodTrend trend;
  final double height;

  String get _summary {
    final average = trend.average;
    return 'Mood chart, last ${trend.range.days} days: ${trend.checkIns} '
        'check-ins, ${trend.missingDays} days missing'
        '${average == null ? '' : ', average ${average.toStringAsFixed(1)} of 5'}.';
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final week = trend.range == TrendRange.week;
    final spots = [
      for (var i = 0; i < trend.days.length; i++)
        trend.days[i].score == null
            ? FlSpot.nullSpot
            : FlSpot(i.toDouble(), trend.days[i].score!.toDouble()),
    ];
    final labelStyle = Theme.of(context).textTheme.labelSmall
        ?.copyWith(color: AppTheme.secondaryText);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          container: true,
          label: _summary,
          excludeSemantics: true,
          child: SizedBox(
            height: height,
            child: LineChart(
              duration: reduceMotion
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              LineChartData(
                minX: 0,
                maxX: (trend.days.length - 1).toDouble(),
                minY: 0.5,
                maxY: 5.5,
                clipData: const FlClipData.all(),
                lineTouchData: const LineTouchData(enabled: false),
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  drawVerticalLine: false,
                  horizontalInterval: 1,
                  checkToShowHorizontalLine: (v) =>
                      v == v.roundToDouble() && v >= 1 && v <= 5,
                  getDrawingHorizontalLine: (_) =>
                      const FlLine(color: AppTheme.outline, strokeWidth: 1),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final score = value.round();
                        if (value != score.toDouble() ||
                            !MoodScale.isValid(score)) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          child: Icon(
                            MoodStyle.icon(score),
                            size: 14,
                            color: MoodStyle.color(score),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 24,
                      interval: 1,
                      getTitlesWidget: (value, meta) {
                        final i = value.round();
                        final last = trend.days.length - 1;
                        if (value != i.toDouble() || i < 0 || i > last) {
                          return const SizedBox.shrink();
                        }
                        // Month: every 7th day, counted back from today.
                        if (!week && (last - i) % 7 != 0) {
                          return const SizedBox.shrink();
                        }
                        final day = trend.days[i].day;
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            week
                                ? DateFormat('E').format(day).substring(0, 2)
                                : DateFormat('MMM d').format(day),
                            style: labelStyle,
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    color: AppTheme.periwinkle,
                    barWidth: 2.5,
                    isCurved: false,
                    dotData: FlDotData(
                      getDotPainter: (spot, _, _, _) => FlDotCirclePainter(
                        radius: week ? 5 : 3.5,
                        color: MoodStyle.color(spot.y.round()),
                        strokeWidth: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text('Gaps are days without a check-in.', style: labelStyle),
        Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Daily values',
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            children: [
              for (final day in trend.days.reversed)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: day.score == null
                      ? const Icon(Icons.remove, color: AppTheme.outline)
                      : MoodDot(score: day.score!, size: 12),
                  title: Text(DateFormat('EEEE, MMMM d').format(day.day)),
                  trailing: Text(
                    day.score == null
                        ? 'No check-in'
                        : '${MoodScale.label(day.score!)} (${day.score})',
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
