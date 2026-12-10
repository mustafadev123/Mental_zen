import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';

/// Screen 7: Reminders. Reminders are off by default.
class RemindersScreen extends StatelessWidget {
  const RemindersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: const ResponsivePage(
        child: StatusCard(
          icon: Icons.notifications_off_outlined,
          title: 'Reminders are off',
          body: 'Daily check-in reminders respect quiet hours and a cap of 2 per day.',
        ),
      ),
    );
  }
}
