import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';
import '../../../domain/services/app_lock_policy.dart';
import '../../app_lock/application/app_lock_controller.dart';
import '../../app_lock/presentation/pin_setup_screen.dart';
import '../../insights/application/wellness_providers.dart';
import '../../today/application/prompt_providers.dart';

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
            _AiSection(),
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

/// AI consent (Section 8 defaults: prompts on, Wellness Insights off), the
/// AI model opt-in, pause, and "Delete derived insights".
class _AiSection extends ConsumerStatefulWidget {
  const _AiSection();

  @override
  ConsumerState<_AiSection> createState() => _AiSectionState();
}

class _AiSectionState extends ConsumerState<_AiSection> {
  bool _busy = false;

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() => _busy = true);
    try {
      await action();
    } catch (_) {
      if (mounted) _toast('Couldn\'t save that change. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteDerived() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete derived insights?'),
        content: const Text(
          'This removes saved prompt feedback and any AI model results. '
          'Your journal entries and check-ins are not touched.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await deleteDerivedInsights(ref);
      if (mounted) _toast('Derived insights deleted.');
    } catch (_) {
      if (mounted) _toast('Couldn\'t delete insights. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final consent = ref.watch(aiConsentProvider);
    final enabled = !_busy;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('AI features', style: textTheme.titleMedium),
            ),
            SwitchListTile(
              title: const Text('Reflective prompts'),
              subtitle: const Text('Uses mood scores and tags only'),
              value: consent.prompts,
              onChanged: enabled
                  ? (on) => _run(() => setPromptsEnabled(ref, enabled: on))
                  : null,
            ),
            SwitchListTile(
              title: const Text('Wellness Insights'),
              subtitle: const Text('Patterns in your journal\'s tone'),
              value: consent.insights,
              onChanged: enabled
                  ? (on) => on
                        ? Navigator.of(context)
                              .pushNamed(AppRoutes.wellnessConsent)
                        : _run(
                            () => updateAiConsent(
                              ref,
                              (c) => c.copyWith(
                                insights: false,
                                insightsModel: false,
                                insightsPaused: false,
                              ),
                            ),
                          )
                  : null,
            ),
            SwitchListTile(
              title: const Text('Allow the AI model'),
              subtitle: const Text(
                'Redacted entries go to OpenAI only when you ask',
              ),
              value: consent.insights && consent.insightsModel,
              onChanged: enabled && consent.insights
                  ? (on) => _run(
                      () => updateAiConsent(
                        ref,
                        (c) => c.copyWith(insightsModel: on),
                      ),
                    )
                  : null,
            ),
            SwitchListTile(
              title: const Text('Pause Wellness Insights'),
              subtitle: const Text('Nothing is analyzed while paused'),
              value: consent.insights && consent.insightsPaused,
              onChanged: enabled && consent.insights
                  ? (on) => _run(
                      () => updateAiConsent(
                        ref,
                        (c) => c.copyWith(insightsPaused: on),
                      ),
                    )
                  : null,
            ),
            ListTile(
              enabled: enabled,
              leading: const Icon(Icons.delete_sweep_outlined),
              title: const Text('Delete derived insights'),
              subtitle: const Text('Prompt feedback and AI model results'),
              onTap: _deleteDerived,
            ),
          ],
        ),
      ),
    );
  }
}
