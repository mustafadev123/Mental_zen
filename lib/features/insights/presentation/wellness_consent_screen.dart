import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';
import '../application/wellness_providers.dart';

/// Wellness Insights' own consent screen. Off by default; the AI model is
/// a separate, optional choice.
class WellnessConsentScreen extends ConsumerStatefulWidget {
  const WellnessConsentScreen({super.key});

  @override
  ConsumerState<WellnessConsentScreen> createState() =>
      _WellnessConsentScreenState();
}

class _WellnessConsentScreenState extends ConsumerState<WellnessConsentScreen> {
  late bool _model = ref.read(aiConsentProvider).insightsModel;
  bool _saving = false;

  Future<void> _apply({required bool on}) async {
    setState(() => _saving = true);
    try {
      await updateAiConsent(
        ref,
        (c) => c.copyWith(
          insights: on,
          insightsModel: on && _model,
          insightsPaused: false,
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(on);
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Couldn\'t save your choice. Try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final on = ref.watch(aiConsentProvider).insights;
    return Scaffold(
      appBar: AppBar(title: const Text('Wellness Insights')),
      body: ResponsivePage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text(
                'Patterns in your journal, if you want them',
                style: textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: 12),
            const _Point(
              icon: Icons.insights_outlined,
              title: 'What it does',
              body:
                  'Looks at the tone of your entries from the last 30 days '
                  'alongside their tags and weekdays, and shows up to 3 '
                  'cards. Each says how many entries it rests on, how '
                  'confident it is, and offers one coping idea from a cited '
                  'source.',
            ),
            const _Point(
              icon: Icons.phone_android_rounded,
              title: 'On this phone',
              body:
                  'Tone is scored on the device with VADER, a published '
                  'sentiment word list (Hutto & Gilbert, 2014). Your journal '
                  'text does not leave the phone for this.',
            ),
            const _Point(
              icon: Icons.health_and_safety_outlined,
              title: 'Limits',
              body:
                  'Not a diagnosis or medical advice, and it can be wrong: '
                  'sarcasm and mixed feelings are hard to read. With too '
                  'little data it shows nothing rather than guess. If recent '
                  'entries mention crisis, you see crisis support instead.',
            ),
            const _Point(
              icon: Icons.tune_rounded,
              title: 'Your control',
              body:
                  'Pause it, turn it off or delete derived insights at any '
                  'time in Privacy and data.',
            ),
            const SizedBox(height: 8),
            Card(
              margin: EdgeInsets.zero,
              child: CheckboxListTile(
                value: _model,
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _model = value ?? false),
                title: const Text('Also allow the AI model (optional)'),
                subtitle: const Text(
                  'Only when you tap "Ask the AI model". Names, places, '
                  'numbers, emails and links are removed on this phone '
                  'first; up to 20 recent entries are then sent through '
                  'our server to OpenAI. Entries that mention crisis are '
                  'never sent.',
                ),
                controlAffinity: ListTileControlAffinity.leading,
              ),
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _saving ? null : () => _apply(on: true),
              child: Text(on ? 'Save choice' : 'Turn on Wellness Insights'),
            ),
            const SizedBox(height: 8),
            if (on)
              OutlinedButton(
                onPressed: _saving ? null : () => _apply(on: false),
                child: const Text('Turn off'),
              )
            else
              TextButton(
                onPressed: _saving ? null : () => Navigator.of(context).pop(),
                child: const Text('Not now'),
              ),
          ],
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppTheme.periwinkle),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(body, style: textTheme.bodyMedium),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
