import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/services/key_vault.dart';
import '../../privacy/application/key_providers.dart';
import '../../privacy/presentation/passphrase_screens.dart';
import '../../reminders/application/reminder_providers.dart';
import '../application/auth_providers.dart';

/// First-run onboarding: three cards (privacy promise with the recovery
/// passphrase, non-diagnostic notice, optional reminder opt-in). Finishing
/// backs up the journal key and creates users/{uid}.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _pageController = PageController();
  final _passphraseForm = GlobalKey<FormState>();
  final _passphrase = TextEditingController();
  final _confirmation = TextEditingController();
  int _page = 0;
  bool _remindersOptIn = false;
  bool _saving = false;
  String? _error;

  static const _pageCount = 3;

  @override
  void dispose() {
    _pageController.dispose();
    _passphrase.dispose();
    _confirmation.dispose();
    super.dispose();
  }

  void _goTo(int page) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;
    if (reduceMotion) {
      _pageController.jumpToPage(page);
    } else {
      _pageController.animateToPage(
        page,
        duration: const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  bool get _passphraseValid =>
      Passphrase.validate(_passphrase.text) == null &&
      Passphrase.confirm(_passphrase.text, _confirmation.text) == null;

  /// The passphrase card cannot be skipped.
  void _next() {
    if (_page == 0 && !_passphraseForm.currentState!.validate()) return;
    FocusScope.of(context).unfocus();
    _goTo(_page + 1);
  }

  Future<void> _finish() async {
    final uid = ref.read(currentUidProvider);
    if (uid == null) return;
    if (!_passphraseValid) {
      _goTo(0);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (_remindersOptIn) {
        // Ask now, while the user is choosing; the app shell registers the
        // device once permission is granted. Declining is fine.
        try {
          await ref.read(pushNotificationsProvider).requestPermission();
        } catch (_) {}
      }
      // Back up the journal key before the profile exists, so a finished
      // onboarding always has a recoverable key.
      await ref.read(keyVaultProvider).create(_passphrase.text);
      final timezone = await ref.read(timezoneSourceProvider).currentIana();
      await ref
          .read(profileRepositoryProvider)
          .completeOnboarding(
            uid: uid,
            timezone: timezone,
            remindersOptIn: _remindersOptIn,
          );
      // The profile stream now emits and the gate moves on to Today.
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Couldn\'t finish setup. Check your connection.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final last = _page == _pageCount - 1;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 20),
              child: Column(
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      '${_page + 1} of $_pageCount',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  Expanded(
                    child: PageView(
                      controller: _pageController,
                      // Swiping cannot skip past the passphrase.
                      physics: const NeverScrollableScrollPhysics(),
                      onPageChanged: (page) => setState(() => _page = page),
                      children: [
                        _OnboardingCard(
                          icon: Icons.lock_outline_rounded,
                          title: 'Your journal stays private',
                          body:
                              'Entries are encrypted on this device before '
                              'they are stored. Only you can read them, and '
                              'you can export or delete everything at any '
                              'time. Set a recovery passphrase to read '
                              'your entries on a new phone.',
                          footer: Form(
                            key: _passphraseForm,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                PassphraseFields(
                                  passphrase: _passphrase,
                                  confirmation: _confirmation,
                                  enabled: !_saving,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  passphraseWarning,
                                  style: Theme.of(context).textTheme.bodySmall
                                      ?.copyWith(color: AppTheme.warning),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const _OnboardingCard(
                          icon: Icons.health_and_safety_outlined,
                          title: 'Not a diagnosis or medical advice',
                          body:
                              'Mental Zen shows gentle patterns from your own '
                              'check-ins. It is not a clinical tool. If you '
                              'are in crisis, call or text 988 in the US.',
                        ),
                        _OnboardingCard(
                          icon: Icons.notifications_none_rounded,
                          title: 'Reminders, only if you want them',
                          body:
                              'A daily check-in reminder that respects quiet '
                              'hours and never sends more than 2 a day. You '
                              'can change this later.',
                          footer: SwitchListTile(
                            value: _remindersOptIn,
                            onChanged: _saving
                                ? null
                                : (value) =>
                                      setState(() => _remindersOptIn = value),
                            title: const Text('Remind me to check in'),
                            contentPadding: EdgeInsets.zero,
                          ),
                        ),
                      ],
                    ),
                  ),
                  _PageDots(count: _pageCount, index: _page),
                  const SizedBox(height: 20),
                  if (_error != null) ...[
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppTheme.error),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Row(
                    children: [
                      if (_page > 0)
                        TextButton(
                          onPressed: _saving ? null : () => _goTo(_page - 1),
                          child: const Text('Back'),
                        ),
                      const Spacer(),
                      FilledButton(
                        onPressed: _saving
                            ? null
                            : last
                            ? _finish
                            : _next,
                        child: _saving
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : Text(
                                last
                                    ? (_error == null ? 'Get started' : 'Retry')
                                    : 'Next',
                              ),
                      ),
                    ],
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

class _OnboardingCard extends StatelessWidget {
  const _OnboardingCard({
    required this.icon,
    required this.title,
    required this.body,
    this.footer,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return SingleChildScrollView(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 48),
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: AppTheme.surfaceHigh,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, color: AppTheme.periwinkle, size: 28),
          ),
          const SizedBox(height: 24),
          Text(title, style: textTheme.headlineSmall),
          const SizedBox(height: 12),
          Text(body, style: textTheme.bodyLarge),
          if (footer != null) ...[const SizedBox(height: 20), footer!],
        ],
      ),
    );
  }
}

class _PageDots extends StatelessWidget {
  const _PageDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Step ${index + 1} of $count',
      excludeSemantics: true,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          for (var i = 0; i < count; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: i == index ? 20 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: i == index ? AppTheme.periwinkle : AppTheme.outline,
                borderRadius: BorderRadius.circular(4),
              ),
            ),
        ],
      ),
    );
  }
}
