import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../domain/services/key_vault.dart';
import '../../auth/application/auth_providers.dart';
import '../application/key_providers.dart';

const passphraseWarning =
    'If you forget this passphrase, encrypted entries cannot be recovered '
    'on a new device. Nobody, including us, can reset it.';

/// Passphrase and confirmation fields; put them inside a [Form].
class PassphraseFields extends StatefulWidget {
  const PassphraseFields({
    super.key,
    required this.passphrase,
    required this.confirmation,
    this.enabled = true,
    this.label = 'Recovery passphrase',
  });

  final TextEditingController passphrase;
  final TextEditingController confirmation;
  final bool enabled;
  final String label;

  @override
  State<PassphraseFields> createState() => _PassphraseFieldsState();
}

class _PassphraseFieldsState extends State<PassphraseFields> {
  bool _hidden = true;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: widget.passphrase,
          enabled: widget.enabled,
          obscureText: _hidden,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            labelText: widget.label,
            helperText: 'At least ${Passphrase.minLength} characters',
            suffixIcon: IconButton(
              tooltip: _hidden ? 'Show passphrase' : 'Hide passphrase',
              icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
              onPressed: () => setState(() => _hidden = !_hidden),
            ),
          ),
          validator: (value) => Passphrase.validate(value ?? ''),
        ),
        const SizedBox(height: 12),
        TextFormField(
          controller: widget.confirmation,
          enabled: widget.enabled,
          obscureText: _hidden,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(labelText: 'Repeat passphrase'),
          validator: (value) =>
              Passphrase.confirm(widget.passphrase.text, value ?? ''),
        ),
      ],
    );
  }
}

/// Sets (or changes) the recovery passphrase for this device's key, or,
/// with [startOver], replaces a forgotten one with a new key.
class SetPassphraseScreen extends ConsumerStatefulWidget {
  const SetPassphraseScreen({super.key, this.startOver = false});

  final bool startOver;

  @override
  ConsumerState<SetPassphraseScreen> createState() =>
      _SetPassphraseScreenState();
}

class _SetPassphraseScreenState extends ConsumerState<SetPassphraseScreen> {
  final _form = GlobalKey<FormState>();
  final _passphrase = TextEditingController();
  final _confirmation = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _passphrase.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final vault = ref.read(keyVaultProvider);
      if (widget.startOver) {
        await vault.startOver(_passphrase.text);
      } else {
        await vault.setPassphrase(_passphrase.text);
      }
      keyChanged(ref);
      if (mounted) Navigator.of(context).pop(true);
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Couldn\'t save. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.startOver ? 'Start over' : 'Recovery passphrase'),
      ),
      body: ResponsivePage(
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                widget.startOver
                    ? 'A new key will be made for this account. Entries '
                          'written with the old key stay locked and cannot '
                          'be read. Check-in scores and tags are not affected.'
                    : 'Your journal key is wrapped with this passphrase so '
                          'you can restore your entries on a new phone.',
                style: textTheme.bodyLarge,
              ),
              const SizedBox(height: 8),
              Text(
                passphraseWarning,
                style: textTheme.bodyMedium?.copyWith(color: AppTheme.warning),
              ),
              const SizedBox(height: 20),
              PassphraseFields(
                passphrase: _passphrase,
                confirmation: _confirmation,
                enabled: !_saving,
                label: widget.startOver
                    ? 'New recovery passphrase'
                    : 'Recovery passphrase',
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: const TextStyle(color: AppTheme.error)),
              ],
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(widget.startOver ? 'Start over' : 'Save passphrase'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A device without the journal key, for an account that has a backup.
class RestoreKeyScreen extends ConsumerStatefulWidget {
  const RestoreKeyScreen({super.key});

  @override
  ConsumerState<RestoreKeyScreen> createState() => _RestoreKeyScreenState();
}

class _RestoreKeyScreenState extends ConsumerState<RestoreKeyScreen> {
  final _passphrase = TextEditingController();
  bool _hidden = true;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _passphrase.dispose();
    super.dispose();
  }

  Future<void> _restore() async {
    if (_passphrase.text.isEmpty) {
      setState(() => _error = 'Enter your recovery passphrase.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(keyVaultProvider).restore(_passphrase.text);
      keyChanged(ref);
    } on WrongPassphraseException {
      if (mounted) {
        setState(() => _error = 'That passphrase doesn\'t match. Try again.');
      }
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Couldn\'t restore. Check your connection.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgot() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Forgot your passphrase?'),
        content: const Text(
          'It cannot be reset. You can start over with a new key: journal '
          'entries and notes written before stay locked for good, while '
          'check-in scores, tags and settings are kept.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Start over'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => const SetPassphraseScreen(startOver: true),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: ResponsivePage(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 32),
              const Icon(
                Icons.key_rounded,
                size: 48,
                color: AppTheme.periwinkle,
              ),
              const SizedBox(height: 16),
              Text(
                'Restore your journal',
                style: textTheme.headlineSmall,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              const Text(
                'This phone doesn\'t have your journal key yet. Enter the '
                'recovery passphrase you set up to read your entries here.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              TextField(
                controller: _passphrase,
                enabled: !_busy,
                obscureText: _hidden,
                autocorrect: false,
                enableSuggestions: false,
                onSubmitted: (_) => _restore(),
                decoration: InputDecoration(
                  labelText: 'Recovery passphrase',
                  errorText: _error,
                  suffixIcon: IconButton(
                    tooltip: _hidden ? 'Show passphrase' : 'Hide passphrase',
                    icon: Icon(
                      _hidden ? Icons.visibility : Icons.visibility_off,
                    ),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _busy ? null : _restore,
                child: _busy
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Restore'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: _busy ? null : _forgot,
                child: const Text('Forgot passphrase?'),
              ),
              TextButton(
                onPressed: _busy
                    ? null
                    : () => ref.read(authRepositoryProvider).signOut(),
                child: const Text('Sign out'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
