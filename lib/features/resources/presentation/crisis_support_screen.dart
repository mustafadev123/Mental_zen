import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';
import 'resource_card.dart';

/// One way to reach a person.
class HelplineAction {
  const HelplineAction(this.label, this.icon, this.uri);

  final String label;
  final IconData icon;
  final Uri uri;
}

class Helpline {
  const Helpline({
    required this.name,
    required this.detail,
    required this.actions,
  });

  final String name;
  final String detail;
  final List<HelplineAction> actions;
}

/// Static so it works offline and never shows generated text.
abstract final class Helplines {
  static final List<Helpline> all = [
    Helpline(
      name: 'Emergency services',
      detail: 'If you or someone else is in immediate danger.',
      actions: [
        HelplineAction('Call 911', Icons.call_rounded, Uri.parse('tel:911')),
      ],
    ),
    Helpline(
      name: '988 Suicide & Crisis Lifeline',
      detail: 'US · free and confidential · 24/7',
      actions: [
        HelplineAction('Call 988', Icons.call_rounded, Uri.parse('tel:988')),
        HelplineAction('Text 988', Icons.sms_outlined, Uri.parse('sms:988')),
        HelplineAction(
          'Chat',
          Icons.chat_bubble_outline_rounded,
          Uri.parse('https://chat.988lifeline.org/'),
        ),
      ],
    ),
    Helpline(
      name: 'Crisis Text Line',
      detail: 'US · text HOME to 741741 · 24/7',
      actions: [
        HelplineAction(
          'Text HOME',
          Icons.sms_outlined,
          Uri.parse('sms:741741?body=HOME'),
        ),
      ],
    ),
    Helpline(
      name: 'Outside the US',
      detail: 'Find a free helpline in your country.',
      actions: [
        HelplineAction(
          'findahelpline.com',
          Icons.public_rounded,
          Uri.parse('https://findahelpline.com/'),
        ),
      ],
    ),
  ];
}

/// Crisis support: helplines first, then a grounding exercise.
class CrisisSupportScreen extends StatelessWidget {
  const CrisisSupportScreen({super.key});

  Future<void> _launch(BuildContext context, HelplineAction action) async {
    var opened = false;
    try {
      opened = await launchUrl(
        action.uri,
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {}
    if (!opened && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Couldn\'t open ${action.label}. Use your phone app instead.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Crisis support')),
      body: ResponsivePage(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('You\'re not alone', style: textTheme.headlineSmall),
            ),
            const SizedBox(height: 6),
            Text(
              'Talking to someone can help right now. These services are '
              'free and available any time.',
              style: textTheme.bodyMedium,
            ),
            const SizedBox(height: 16),
            for (final helpline in Helplines.all) ...[
              Card(
                margin: EdgeInsets.zero,
                color: AppTheme.crisisSurface,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(helpline.name, style: textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(helpline.detail, style: textTheme.bodySmall),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final action in helpline.actions)
                            FilledButton.tonalIcon(
                              onPressed: () => _launch(context, action),
                              icon: Icon(action.icon, size: 18),
                              label: Text(action.label),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
            ],
            const SizedBox(height: 14),
            const GroundingExercise(),
            const SizedBox(height: 20),
            const ResourceDisclosure(),
          ],
        ),
      ),
    );
  }
}

class GroundingStep {
  const GroundingStep(this.count, this.sense, this.prompt);

  final int count;
  final String sense;
  final String prompt;
}

/// 5-4-3-2-1 grounding, one step at a time.
class GroundingExercise extends StatefulWidget {
  const GroundingExercise({super.key});

  static const steps = [
    GroundingStep(5, 'see', 'Look around and name five things you can see.'),
    GroundingStep(4, 'feel', 'Notice four things you can feel or touch.'),
    GroundingStep(3, 'hear', 'Listen for three things you can hear.'),
    GroundingStep(2, 'smell', 'Find two things you can smell.'),
    GroundingStep(1, 'taste', 'Notice one thing you can taste.'),
  ];

  @override
  State<GroundingExercise> createState() => _GroundingExerciseState();
}

class _GroundingExerciseState extends State<GroundingExercise> {
  /// -1 before starting; steps.length when finished.
  int _step = -1;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    const steps = GroundingExercise.steps;
    final Widget body;
    if (_step < 0) {
      body = Column(
        key: const ValueKey('start'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Use your senses to bring your attention back to the present.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () => setState(() => _step = 0),
            child: const Text('Start'),
          ),
        ],
      );
    } else if (_step >= steps.length) {
      body = Column(
        key: const ValueKey('done'),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Well done. Take a slow breath. You can repeat this whenever '
            'you need to.',
            style: textTheme.bodyMedium,
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => setState(() => _step = 0),
            child: const Text('Start again'),
          ),
        ],
      );
    } else {
      final step = steps[_step];
      body = Column(
        key: ValueKey(_step),
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Step ${_step + 1} of ${steps.length}',
            style: textTheme.labelMedium?.copyWith(
              color: AppTheme.secondaryText,
            ),
          ),
          const SizedBox(height: 4),
          Semantics(
            liveRegion: true,
            child: Text(
              '${step.count} ${step.count == 1 ? 'thing' : 'things'} you can '
              '${step.sense}',
              style: textTheme.titleLarge,
            ),
          ),
          const SizedBox(height: 4),
          Text(step.prompt, style: textTheme.bodyMedium),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: (_step + 1) / steps.length,
            semanticsLabel: 'Grounding progress',
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (_step > 0)
                OutlinedButton(
                  onPressed: () => setState(() => _step--),
                  child: const Text('Back'),
                ),
              FilledButton(
                onPressed: () => setState(() => _step++),
                child: Text(_step == steps.length - 1 ? 'Finish' : 'Next'),
              ),
            ],
          ),
        ],
      );
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              header: true,
              child: Text('5-4-3-2-1 grounding', style: textTheme.titleMedium),
            ),
            const SizedBox(height: 8),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 200),
              child: body,
            ),
            const SizedBox(height: 10),
            Text(
              'Source: University of Rochester Medical Center',
              style: textTheme.bodySmall?.copyWith(
                color: AppTheme.secondaryText,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
