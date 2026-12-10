import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';

/// Crisis support. Static content only, so it works offline and never shows
/// generated text.
class CrisisSupportScreen extends StatelessWidget {
  const CrisisSupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Crisis support')),
      body: ResponsivePage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('You\'re not alone', style: textTheme.headlineSmall),
            const SizedBox(height: 6),
            Text(
              'If you\'re in immediate danger, call 911.',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            Card(
              color: AppTheme.crisisSurface,
              child: ListTile(
                title: const Text('988 Suicide & Crisis Lifeline'),
                subtitle: const Text('US · call or text 988 · 24/7'),
                trailing: const Icon(Icons.phone_rounded),
                onTap: () => launchUrl(Uri.parse('tel:988')),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
