import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../application/app_lock_controller.dart';
import 'pin_pad.dart';

/// "Unlock Mental Zen" (Screen 1, alternate state). Fingerprint first when
/// available, PIN as the fallback. App content is never drawn behind it.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  bool _showPin = false;
  String? _error;
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    final lock = ref.read(appLockControllerProvider);
    _showPin = !lock.canUseBiometrics;
    if (lock.canUseBiometrics) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _useBiometrics());
    }
    _startTickerIfLockedOut();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Duration? _remainingLockout() {
    final until = ref.read(appLockControllerProvider).lockoutUntil;
    if (until == null) return null;
    final left = until.difference(ref.read(clockProvider).now());
    return left.isNegative ? null : left;
  }

  void _startTickerIfLockedOut() {
    _ticker?.cancel();
    if (_remainingLockout() == null) return;
    _ticker = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return timer.cancel();
      setState(() {});
      if (_remainingLockout() == null) timer.cancel();
    });
  }

  Future<void> _useBiometrics() async {
    final ok = await ref
        .read(appLockControllerProvider.notifier)
        .unlockWithBiometrics();
    if (!mounted || ok) return;
    setState(() {
      _showPin = true;
      _error = 'Fingerprint not recognised. Use your PIN.';
    });
  }

  Future<bool> _submitPin(String pin) async {
    final result = await ref
        .read(appLockControllerProvider.notifier)
        .unlockWithPin(pin);
    if (!mounted) return true;
    switch (result) {
      case PinResult.success:
        return true;
      case PinResult.wrong:
        setState(() => _error = 'Incorrect PIN. Try again.');
      case PinResult.lockedOut:
        setState(() => _error = null);
        _startTickerIfLockedOut();
    }
    return false;
  }

  Future<void> _forgotPin() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Forgot your PIN?'),
        content: const Text(
          'You\'ll be signed out and the app lock will be removed from this '
          'device. Sign in again with your password to continue. Your '
          'journal is not deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Sign out'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(appLockControllerProvider.notifier).forgetPinAndSignOut();
  }

  @override
  Widget build(BuildContext context) {
    final lock = ref.watch(appLockControllerProvider);
    final textTheme = Theme.of(context).textTheme;
    final remaining = _remainingLockout();

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(
                      color: AppTheme.surfaceHigh,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.lock_rounded,
                      color: AppTheme.periwinkle,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text('Unlock Mental Zen', style: textTheme.titleLarge),
                  const SizedBox(height: 6),
                  Text(
                    'Your journal stays private.',
                    style: textTheme.bodySmall,
                  ),
                  const SizedBox(height: 24),
                  if (remaining != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        'Too many attempts. Try again in '
                        '${remaining.inSeconds + 1} s.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppTheme.warning),
                      ),
                    )
                  else if (_error != null)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _error!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppTheme.error),
                      ),
                    ),
                  const SizedBox(height: 16),
                  if (_showPin)
                    PinPad(onSubmitted: _submitPin, enabled: remaining == null)
                  else ...[
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _useBiometrics,
                        icon: const Icon(Icons.fingerprint_rounded),
                        label: const Text('Use fingerprint'),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton(
                        onPressed: () => setState(() => _showPin = true),
                        child: const Text('Use PIN'),
                      ),
                    ),
                  ],
                  if (_showPin && lock.canUseBiometrics)
                    TextButton.icon(
                      onPressed: _useBiometrics,
                      icon: const Icon(Icons.fingerprint_rounded),
                      label: const Text('Use fingerprint'),
                    ),
                  const SizedBox(height: 12),
                  TextButton(
                    onPressed: _forgotPin,
                    child: const Text('Forgot PIN?'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
