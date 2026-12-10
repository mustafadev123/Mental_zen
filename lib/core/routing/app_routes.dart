import 'package:material_ui/material_ui.dart';

import '../../features/insights/presentation/insight_detail_screen.dart';
import '../../features/insights/presentation/wellness_consent_screen.dart';
import '../../features/journal/presentation/journal_editor_screen.dart';
import '../../features/privacy/presentation/privacy_screen.dart';
import '../../features/reminders/presentation/reminders_screen.dart';
import '../../features/resources/presentation/crisis_support_screen.dart';
import '../../features/settings/presentation/settings_screen.dart';

/// Arguments for the journal editor. A null [entryId] creates a new entry;
/// [prefilledPrompt] comes from an accepted reflective prompt and is only
/// placed in the editor, never saved silently.
class JournalEditorArgs {
  const JournalEditorArgs({this.entryId, this.prefilledPrompt});

  final String? entryId;
  final String? prefilledPrompt;
}

/// Named routes pushed on top of the bottom-navigation shell (see the
/// navigation map in Appendix A). The four tabs live inside the shell.
abstract final class AppRoutes {
  static const settings = '/settings';
  static const reminders = '/reminders';
  static const privacy = '/privacy';
  static const journalEditor = '/journal/editor';
  static const insightDetail = '/insights/detail';
  static const crisis = '/crisis';
  static const wellnessConsent = '/insights/wellness-consent';

  static Route<dynamic>? onGenerateRoute(RouteSettings settings) {
    final Widget? page = switch (settings.name) {
      AppRoutes.settings => const SettingsScreen(),
      AppRoutes.reminders => const RemindersScreen(),
      AppRoutes.privacy => const PrivacyScreen(),
      AppRoutes.crisis => const CrisisSupportScreen(),
      AppRoutes.wellnessConsent => const WellnessConsentScreen(),
      AppRoutes.journalEditor => JournalEditorScreen(
        args: settings.arguments is JournalEditorArgs
            ? settings.arguments! as JournalEditorArgs
            : const JournalEditorArgs(),
      ),
      AppRoutes.insightDetail => InsightDetailScreen(
        insightId: settings.arguments is String
            ? settings.arguments! as String
            : '',
      ),
      _ => null,
    };
    if (page == null) return null;
    return MaterialPageRoute<void>(builder: (_) => page, settings: settings);
  }
}
