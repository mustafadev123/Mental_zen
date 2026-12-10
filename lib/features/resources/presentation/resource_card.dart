import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/providers/telemetry_providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/models/wellness_resource.dart';
import '../../../domain/services/telemetry.dart';

/// Shown on every resource screen (Section 5): non-clinical and crisis
/// disclosure.
class ResourceDisclosure extends StatelessWidget {
  const ResourceDisclosure({super.key});

  static const String text =
      'Mental Zen is not a crisis service or a substitute for professional '
      'care. If you are in danger, call 911. In the US you can call or text '
      '988 at any time.';

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Icon(
          Icons.info_outline_rounded,
          size: 18,
          color: AppTheme.secondaryText,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: AppTheme.secondaryText),
          ),
        ),
      ],
    );
  }
}

IconData categoryIcon(ResourceCategory category) => switch (category) {
  ResourceCategory.breathing => Icons.air_rounded,
  ResourceCategory.grounding => Icons.spa_outlined,
  ResourceCategory.sleep => Icons.bedtime_outlined,
  ResourceCategory.stress => Icons.self_improvement_rounded,
  ResourceCategory.crisis => Icons.support_agent_rounded,
};

Future<void> openSource(BuildContext context, WellnessResource resource) async {
  ProviderScope.containerOf(
    context,
    listen: false,
  ).read(analyticsProvider).log(AppEvent.resourceOpened);
  final opened = await launchUrl(
    Uri.parse(resource.sourceUrl),
    mode: LaunchMode.externalApplication,
  );
  if (!opened && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Couldn\'t open ${resource.sourceUrl}')),
    );
  }
}

/// One resource (stateless): title, summary, cited source, save toggle.
class ResourceCard extends StatelessWidget {
  const ResourceCard({
    super.key,
    required this.resource,
    required this.saved,
    required this.onToggleSaved,
    required this.onOpen,
  });

  final WellnessResource resource;
  final bool saved;
  final VoidCallback onToggleSaved;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final accent = resource.isCrisis ? AppTheme.error : AppTheme.periwinkle;
    return Card(
      margin: EdgeInsets.zero,
      color: resource.isCrisis ? AppTheme.crisisSurface : null,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 4, 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Icon(categoryIcon(resource.category), color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(resource.title, style: textTheme.titleMedium),
                    const SizedBox(height: 4),
                    Text(resource.summary, style: textTheme.bodyMedium),
                    const SizedBox(height: 8),
                    Text(
                      'Source: ${resource.source}',
                      style: textTheme.bodySmall?.copyWith(
                        color: AppTheme.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: saved ? 'Remove from saved' : 'Save',
                isSelected: saved,
                onPressed: onToggleSaved,
                icon: const Icon(Icons.bookmark_border_rounded),
                selectedIcon: const Icon(
                  Icons.bookmark_rounded,
                  color: AppTheme.mint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full resource: steps (available offline), the cited source and a link.
Future<void> showResourceSheet(
  BuildContext context, {
  required WellnessResource resource,
  required bool saved,
  required VoidCallback onToggleSaved,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) {
      final textTheme = Theme.of(sheetContext).textTheme;
      // useSafeArea pads only the top; keep actions above the nav bar.
      return SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          24 + MediaQuery.paddingOf(sheetContext).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              resource.category.label.toUpperCase(),
              style: textTheme.labelSmall?.copyWith(
                color: AppTheme.secondaryText,
                letterSpacing: 1,
              ),
            ),
            const SizedBox(height: 4),
            Semantics(
              header: true,
              child: Text(resource.title, style: textTheme.headlineSmall),
            ),
            const SizedBox(height: 8),
            Text(resource.summary, style: textTheme.bodyLarge),
            if (resource.steps.isNotEmpty) ...[
              const SizedBox(height: 16),
              for (var i = 0; i < resource.steps.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundColor: AppTheme.surfaceHigh,
                        child: Text('${i + 1}', style: textTheme.labelSmall),
                      ),
                      const SizedBox(width: 12),
                      Expanded(child: Text(resource.steps[i])),
                    ],
                  ),
                ),
            ],
            const SizedBox(height: 12),
            Text('Source: ${resource.source}', style: textTheme.bodySmall),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: () => openSource(sheetContext, resource),
                  icon: const Icon(Icons.open_in_new_rounded, size: 18),
                  label: const Text('Open source'),
                ),
                OutlinedButton.icon(
                  onPressed: () {
                    onToggleSaved();
                    Navigator.of(sheetContext).pop();
                  },
                  icon: Icon(
                    saved
                        ? Icons.bookmark_remove_outlined
                        : Icons.bookmark_add_outlined,
                    size: 18,
                  ),
                  label: Text(saved ? 'Remove from saved' : 'Save'),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const ResourceDisclosure(),
          ],
        ),
      );
    },
  );
}
