import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/responsive_page.dart';

/// Insight detail: basis, confidence and feedback for one insight id.
class InsightDetailScreen extends StatelessWidget {
  const InsightDetailScreen({super.key, required this.insightId});

  final String insightId;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Insight')),
      body: ResponsivePage(
        child: Text(
          'Not a diagnosis or medical advice.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}
