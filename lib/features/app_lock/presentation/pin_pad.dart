import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../domain/services/app_lock_policy.dart';

/// Numeric PIN entry: dots for progress and a 3×4 keypad. Every key has a
/// screen-reader label; the digits themselves are never announced.
class PinPad extends StatefulWidget {
  const PinPad({
    super.key,
    required this.onSubmitted,
    this.enabled = true,
    this.submitLabel = 'Unlock',
  });

  /// Called with the entered PIN. Return true to keep the entry (e.g. the
  /// screen is closing), false to clear it for another try.
  final Future<bool> Function(String pin) onSubmitted;
  final bool enabled;
  final String submitLabel;

  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> {
  String _pin = '';
  bool _busy = false;

  bool get _active => widget.enabled && !_busy;

  void _press(String digit) {
    if (!_active || _pin.length >= AppLockPolicy.maxPinLength) return;
    setState(() => _pin += digit);
  }

  void _backspace() {
    if (!_active || _pin.isEmpty) return;
    setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  Future<void> _submit() async {
    if (!_active || _pin.length < AppLockPolicy.minPinLength) return;
    setState(() => _busy = true);
    final keep = await widget.onSubmitted(_pin);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (!keep) _pin = '';
    });
  }

  @override
  Widget build(BuildContext context) {
    final slots = _pin.length < AppLockPolicy.minPinLength
        ? AppLockPolicy.minPinLength
        : _pin.length;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: '${_pin.length} digits entered',
          excludeSemantics: true,
          child: SizedBox(
            height: 20,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < slots; i++)
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 7),
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i < _pin.length
                          ? AppTheme.periwinkle
                          : Colors.transparent,
                      border: Border.all(color: AppTheme.secondaryText),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final digit in row)
                _Key(label: digit, onTap: _active ? () => _press(digit) : null),
            ],
          ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _Key(
              icon: Icons.backspace_outlined,
              semanticLabel: 'Delete digit',
              onTap: _active && _pin.isNotEmpty ? _backspace : null,
            ),
            _Key(label: '0', onTap: _active ? () => _press('0') : null),
            _Key(
              icon: Icons.check_rounded,
              semanticLabel: widget.submitLabel,
              emphasized: true,
              onTap: _active && _pin.length >= AppLockPolicy.minPinLength
                  ? _submit
                  : null,
            ),
          ],
        ),
      ],
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    this.label,
    this.icon,
    this.semanticLabel,
    this.emphasized = false,
    required this.onTap,
  });

  final String? label;
  final IconData? icon;
  final String? semanticLabel;
  final bool emphasized;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final background = emphasized && enabled
        ? AppTheme.periwinkle
        : AppTheme.surfaceHigh;
    final foreground = emphasized && enabled
        ? AppTheme.background
        : enabled
        ? AppTheme.primaryText
        : AppTheme.secondaryText.withValues(alpha: 0.5);
    return Padding(
      padding: const EdgeInsets.all(6),
      child: Semantics(
        button: true,
        enabled: enabled,
        label: semanticLabel ?? label,
        excludeSemantics: true,
        child: Material(
          color: background,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(
              width: 64,
              height: 64,
              child: Center(
                child: icon != null
                    ? Icon(icon, color: foreground)
                    : Text(
                        label!,
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w500,
                          color: foreground,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
