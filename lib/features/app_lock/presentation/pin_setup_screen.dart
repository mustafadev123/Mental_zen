import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../application/app_lock_controller.dart';
import 'pin_pad.dart';

/// Choose a new PIN (enter twice) and turn the app lock on. Pops true when
/// the lock is enabled.
class PinSetupScreen extends ConsumerStatefulWidget {
  const PinSetupScreen({super.key});

  @override
  ConsumerState<PinSetupScreen> createState() => _PinSetupScreenState();
}

class _PinSetupScreenState extends ConsumerState<PinSetupScreen> {
  String? _first;
  String? _error;
  int _attempt = 0;

  Future<bool> _onSubmitted(String pin) async {
    final first = _first;
    if (first == null) {
      setState(() {
        _first = pin;
        _error = null;
        _attempt++;
      });
      return false;
    }
    if (pin != first) {
      setState(() {
        _first = null;
        _error = 'PINs didn\'t match. Choose your PIN again.';
        _attempt++;
      });
      return false;
    }
    await ref.read(appLockControllerProvider.notifier).enable(pin);
    if (mounted) Navigator.of(context).pop(true);
    return true;
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final confirming = _first != null;
    return Scaffold(
      appBar: AppBar(title: const Text('Set up app lock')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  confirming ? 'Confirm your PIN' : 'Choose a 4–6 digit PIN',
                  style: textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(
                  'Used when fingerprint isn\'t available. It never leaves '
                  'this device.',
                  textAlign: TextAlign.center,
                  style: textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                if (_error != null)
                  Text(
                    _error!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.error),
                  ),
                const SizedBox(height: 16),
                PinPad(
                  key: ValueKey(_attempt),
                  submitLabel: confirming ? 'Confirm PIN' : 'Next',
                  onSubmitted: _onSubmitted,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks for the current PIN before the lock is turned off. Pops true when
/// the lock was disabled.
class PinConfirmScreen extends ConsumerStatefulWidget {
  const PinConfirmScreen({super.key});

  @override
  ConsumerState<PinConfirmScreen> createState() => _PinConfirmScreenState();
}

class _PinConfirmScreenState extends ConsumerState<PinConfirmScreen> {
  String? _error;

  Future<bool> _onSubmitted(String pin) async {
    final result = await ref
        .read(appLockControllerProvider.notifier)
        .disable(pin);
    if (!mounted) return true;
    switch (result) {
      case PinResult.success:
        Navigator.of(context).pop(true);
        return true;
      case PinResult.wrong:
        setState(() => _error = 'Incorrect PIN. Try again.');
      case PinResult.lockedOut:
        setState(() => _error = 'Too many attempts. Try again later.');
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Turn off app lock')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                Text(
                  'Enter your current PIN',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                if (_error != null)
                  Text(_error!, style: const TextStyle(color: AppTheme.error)),
                const SizedBox(height: 16),
                PinPad(submitLabel: 'Turn off', onSubmitted: _onSubmitted),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
