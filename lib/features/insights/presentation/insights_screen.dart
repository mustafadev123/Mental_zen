import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';

/// Screen 5: Insights. Trends are shown only with at least 7 check-ins.
class InsightsScreen extends StatelessWidget {
  const InsightsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Insights', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          const StatusCard(
            icon: Icons.insights_outlined,
            title: 'Not enough data yet',
            body: 'Trends appear after 7 check-ins so they don\'t mislead.',
          ),
          const SizedBox(height: 12),
          Text(
            'Patterns, not diagnoses. Based on your check-ins only.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
