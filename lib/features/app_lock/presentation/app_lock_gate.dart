import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../application/app_lock_controller.dart';
import 'lock_screen.dart';

/// Wraps the whole navigator (MaterialApp.builder) so the lock also covers
/// pushed screens such as the journal editor. Locked content stays mounted,
/// so unsaved drafts survive, but it is offstage and never painted.
class AppLockGate extends ConsumerStatefulWidget {
  const AppLockGate({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<AppLockGate> createState() => _AppLockGateState();
}

class _AppLockGateState extends ConsumerState<AppLockGate> {
  late final AppLifecycleListener _lifecycle;

  /// True while the app is not in the foreground: a plain cover is drawn so
  /// the app switcher snapshot shows no journal content.
  bool _obscured = false;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onInactive: () => setState(() => _obscured = true),
      onHide: () {
        if (!ref.read(firebaseReadyProvider)) return;
        ref.read(appLockControllerProvider.notifier).onBackgrounded();
      },
      onResume: () {
        setState(() => _obscured = false);
        if (!ref.read(firebaseReadyProvider)) return;
        ref.read(appLockControllerProvider.notifier).onResumed();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(firebaseReadyProvider)) return widget.child;

    final lock = ref.watch(appLockControllerProvider);
    final signedIn = ref.watch(currentUidProvider) != null;
    final hideContent =
        signedIn &&
        (!lock.loaded || lock.locked || (_obscured && lock.enabled));

    return Stack(
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: hideContent,
          child: TickerMode(enabled: !hideContent, child: widget.child),
        ),
        if (signedIn && lock.locked)
          // Own navigator so the lock screen can show its confirm dialog.
          HeroControllerScope.none(
            child: Navigator(
              onGenerateRoute: (_) =>
                  MaterialPageRoute<void>(builder: (_) => const LockScreen()),
            ),
          )
        else if (hideContent)
          const _PrivacyCover(),
      ],
    );
  }
}

class _PrivacyCover extends StatelessWidget {
  const _PrivacyCover();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: AppTheme.background,
      child: Center(
        child: Icon(
          Icons.self_improvement_rounded,
          size: 48,
          color: AppTheme.periwinkle,
          semanticLabel: 'Mental Zen',
        ),
      ),
    );
  }
}
