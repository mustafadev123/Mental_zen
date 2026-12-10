import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/repositories/account_repository.dart';
import '../../../domain/services/app_lock_policy.dart';
import '../../../domain/services/key_vault.dart';
import '../../auth/application/auth_providers.dart';
import '../../app_lock/application/app_lock_controller.dart';
import '../../app_lock/presentation/pin_setup_screen.dart';
import '../../insights/application/wellness_providers.dart';
import '../../today/application/prompt_providers.dart';
import '../application/key_providers.dart';
import '../application/privacy_providers.dart';
import 'passphrase_screens.dart';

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
            SizedBox(height: 16),
            _DataSection(),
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
            const _RecoveryTile(),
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

/// Recovery passphrase: set one (accounts from before key recovery) or
/// change it.
class _RecoveryTile extends ConsumerWidget {
  const _RecoveryTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final status = ref.watch(keyStatusProvider).value;
    final missing = status == KeyStatus.noBackup;
    return ListTile(
      leading: Icon(
        missing ? Icons.key_off_outlined : Icons.key_outlined,
        color: missing ? AppTheme.warning : null,
      ),
      title: Text(
        missing ? 'Set a recovery passphrase' : 'Change recovery passphrase',
      ),
      subtitle: Text(
        missing
            ? 'Without one, a new phone cannot read your entries'
            : 'Restores your entries on a new phone',
      ),
      enabled: status != null,
      onTap: () async {
        final saved = await Navigator.of(context).push<bool>(
          MaterialPageRoute(builder: (_) => const SetPassphraseScreen()),
        );
        if (saved == true && context.mounted) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              const SnackBar(content: Text('Recovery passphrase saved.')),
            );
        }
      },
    );
  }
}

/// Export as JSON and "Delete all data" (typed DELETE).
class _DataSection extends ConsumerStatefulWidget {
  const _DataSection();

  @override
  ConsumerState<_DataSection> createState() => _DataSectionState();
}

class _DataSectionState extends ConsumerState<_DataSection> {
  bool _exporting = false;
  bool _deleting = false;

  void _toast(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), action: action));
  }

  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final summary = await exportMyData(ref);
      if (!mounted) return;
      final unreadable = summary.unreadable == 0
          ? ''
          : ' ${summary.unreadable} couldn\'t be decrypted on this device.';
      _toast(
        'Export ready: ${summary.entries} entries and '
        '${summary.checkIns} check-ins.$unreadable',
      );
    } catch (_) {
      if (mounted) {
        _toast(
          'Couldn\'t export your data.',
          action: SnackBarAction(label: 'Retry', onPressed: _export),
        );
      }
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  Future<void> _delete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => const DeleteAllDialog(),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _deleting = true);
    try {
      await deleteAllMyData(ref);
      // Signed out: close the pushed screens so the gate's Sign In shows.
      if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
    } on RecentLoginRequired {
      if (!mounted) return;
      setState(() => _deleting = false);
      await showDialog<void>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Sign in again first'),
          content: const Text(
            'For your security, deleting an account needs a recent sign-in. '
            'Sign out, sign back in, then choose Delete all data again.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Not now'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                ref.read(authRepositoryProvider).signOut();
                Navigator.of(context).popUntil((route) => route.isFirst);
              },
              child: const Text('Sign out'),
            ),
          ],
        ),
      );
    } catch (_) {
      if (mounted) {
        _toast(
          'Couldn\'t delete everything. It\'s safe to try again.',
          action: SnackBarAction(label: 'Retry', onPressed: _delete),
        );
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final busy = _exporting || _deleting;
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text('Your data', style: textTheme.titleMedium),
            ),
            ListTile(
              enabled: !busy,
              leading: _exporting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.download_outlined),
              title: Text(_exporting ? 'Exporting…' : 'Export as JSON'),
              subtitle: const Text(
                'Entries, check-ins, insights and settings, decrypted on '
                'this device',
              ),
              onTap: _export,
            ),
            ListTile(
              enabled: !busy,
              leading: _deleting
                  ? const SizedBox(
                      width: 24,
                      height: 24,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.delete_forever_outlined,
                      color: AppTheme.error,
                    ),
              title: Text(
                _deleting ? 'Deleting…' : 'Delete all data',
                style: const TextStyle(color: AppTheme.error),
              ),
              subtitle: const Text(
                'Every entry, check-in and setting, and your account',
              ),
              onTap: _delete,
            ),
          ],
        ),
      ),
    );
  }
}

/// Typed confirmation: the button only works once DELETE is typed.
class DeleteAllDialog extends StatefulWidget {
  const DeleteAllDialog({super.key});

  @override
  State<DeleteAllDialog> createState() => _DeleteAllDialogState();
}

class _DeleteAllDialogState extends State<DeleteAllDialog> {
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = _typed.text.trim() == 'DELETE';
    return AlertDialog(
      title: const Text('Delete all data?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'This permanently deletes every journal entry, check-in, '
            'insight, saved resource and reminder, and your account. It '
            'cannot be undone. Export first if you want a copy.',
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _typed,
            autofocus: true,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(
              labelText: 'Type DELETE to confirm',
            ),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppTheme.error),
          onPressed: ready ? () => Navigator.of(context).pop(true) : null,
          child: const Text('Delete everything'),
        ),
      ],
    );
  }
}
