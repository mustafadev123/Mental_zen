import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../auth/application/auth_providers.dart';

/// Profile and Settings, opened from the avatar on Today. Links to
/// Reminders and Privacy and Data.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final User? user = ref.watch(authStateProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Profile and settings')),
      body: ResponsivePage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (user != null)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.person_outline_rounded),
                  // Email accounts have an empty display name.
                  title: Text(
                    (user.displayName?.trim().isNotEmpty ?? false)
                        ? user.displayName!
                        : (user.email ?? 'Signed in'),
                  ),
                  subtitle: (user.displayName?.trim().isNotEmpty ?? false)
                      ? Text(user.email ?? '')
                      : null,
                ),
              ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: const Text('Reminders'),
                    subtitle: const Text('Times, quiet hours and delivery log'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.reminders),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.privacy_tip_outlined),
                    title: const Text('Privacy and data'),
                    subtitle: const Text('AI consent, export and delete'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                    onTap: () =>
                        Navigator.of(context).pushNamed(AppRoutes.privacy),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (user != null)
              OutlinedButton.icon(
                onPressed: () async {
                  await ref.read(authRepositoryProvider).signOut();
                  if (context.mounted) {
                    Navigator.of(context).popUntil((route) => route.isFirst);
                  }
                },
                icon: const Icon(Icons.logout_rounded),
                label: const Text('Sign out'),
              ),
          ],
        ),
      ),
    );
  }
}
