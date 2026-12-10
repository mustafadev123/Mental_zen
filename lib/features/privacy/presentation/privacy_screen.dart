import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';
import '../../../domain/services/app_lock_policy.dart';
import '../../app_lock/application/app_lock_controller.dart';
import '../../app_lock/presentation/pin_setup_screen.dart';

/// Screen 8: Privacy and Data. AI consent, security, export and delete.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Privacy and data')),
      body: const ResponsivePage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            StatusCard(
              icon: Icons.privacy_tip_outlined,
              title: 'Your data stays yours',
              body:
                  'Journal text is encrypted on this device. Reflective '
                  'prompts use mood scores and tags only.',
            ),
            SizedBox(height: 16),
            _SecuritySection(),
          ],
        ),
      ),
    );
  }
}

class _SecuritySection extends ConsumerWidget {
  const _SecuritySection();

  static String _label(Duration timeout) =>
      timeout.inMinutes == 1 ? '1 min' : '${timeout.inMinutes} min';

  Future<void> _toggleLock(BuildContext context, bool on) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => on ? const PinSetupScreen() : const PinConfirmScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lock = ref.watch(appLockControllerProvider);
    final controller = ref.read(appLockControllerProvider.notifier);
    final textTheme = Theme.of(context).textTheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('Security', style: textTheme.titleMedium),
            ),
            SwitchListTile(
              title: const Text('App lock'),
              subtitle: const Text(
                'Fingerprint or PIN after time in the background',
              ),
              value: lock.enabled,
              onChanged: lock.loaded ? (on) => _toggleLock(context, on) : null,
            ),
            ListTile(
              enabled: lock.enabled,
              title: const Text('Lock after'),
              trailing: DropdownButton<Duration>(
                value: lock.settings.timeout,
                underline: const SizedBox.shrink(),
                onChanged: lock.enabled
                    ? (value) {
                        if (value != null) controller.setTimeout(value);
                      }
                    : null,
                items: [
                  for (final choice in AppLockPolicy.timeoutChoices)
                    DropdownMenuItem(
                      value: choice,
                      child: Text(_label(choice)),
                    ),
                ],
              ),
            ),
            if (lock.biometricsAvailable)
              SwitchListTile(
                title: const Text('Unlock with fingerprint'),
                value: lock.enabled && lock.settings.biometricsEnabled,
                onChanged: lock.enabled
                    ? controller.setBiometricsEnabled
                    : null,
              ),
          ],
        ),
      ),
    );
  }
}
