import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../data/services/resource_catalog.dart';
import 'crisis_support_card.dart';

/// Screen 6: Resources. Crisis entry stays pinned at the top.
class ResourcesScreen extends StatelessWidget {
  const ResourcesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Resources', style: textTheme.headlineSmall),
          const SizedBox(height: 16),
          CrisisSupportCard(
            onOpen: () => Navigator.of(context).pushNamed(AppRoutes.crisis),
          ),
          const SizedBox(height: 12),
          for (final resource in ResourceCatalog.entries) ...[
            Card(
              child: ListTile(
                title: Text(resource.title),
                subtitle: Text(
                  '${resource.summary}\nSource: ${resource.source}',
                ),
                isThreeLine: true,
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () => launchUrl(Uri.parse(resource.url)),
              ),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          Text(
            'Mental Zen is not a substitute for professional care.',
            style: textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
