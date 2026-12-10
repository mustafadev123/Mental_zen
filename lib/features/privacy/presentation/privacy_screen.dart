import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';

/// Screen 8: Privacy and Data. AI consent, export and delete.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy and data')),
      body: const ResponsivePage(
        child: StatusCard(
          icon: Icons.privacy_tip_outlined,
          title: 'Your data stays yours',
          body:
              'Journal text is encrypted on this device. Reflective prompts use '
              'mood scores and tags only.',
        ),
      ),
    );
  }
}
