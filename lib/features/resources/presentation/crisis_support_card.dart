import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';

/// "Need support now?" shortcut. Shown on Today and pinned on Resources so
/// crisis support is never more than two taps away.
class CrisisSupportCard extends StatelessWidget {
  const CrisisSupportCard({super.key, required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      label: 'Need support now? Open crisis lines and a grounding exercise',
      excludeSemantics: true,
      child: Card(
        color: AppTheme.crisisSurface,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Need support now?', style: textTheme.titleSmall),
                      const SizedBox(height: 2),
                      Text(
                        'Crisis lines and grounding',
                        style: textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                FilledButton.tonal(
                  onPressed: onOpen,
                  child: const Text('Open'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
