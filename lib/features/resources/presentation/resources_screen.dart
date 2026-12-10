import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/repository_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../domain/models/wellness_resource.dart';
import '../../../domain/repositories/save_outcome.dart';
import 'crisis_support_card.dart';
import 'resource_card.dart';

/// Screen 6: Resources. Crisis support stays pinned at the top; Browse
/// filters by category, Saved lists bookmarked items. The bundled catalog
/// shows first, so the screen works offline.
class ResourcesScreen extends ConsumerStatefulWidget {
  const ResourcesScreen({super.key});

  @override
  ConsumerState<ResourcesScreen> createState() => _ResourcesScreenState();
}

class _ResourcesScreenState extends ConsumerState<ResourcesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 2, vsync: this)
    ..addListener(() {
      if (!_tabs.indexIsChanging) setState(() {});
    });

  /// null means All.
  ResourceCategory? _filter;

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _toggleSaved(WellnessResource resource, bool saved) async {
    final repository = ref.read(resourceRepositoryProvider);
    try {
      final outcome = saved
          ? await repository.unsave(resource.id)
          : await repository.save(resource.id);
      if (!mounted) return;
      final verb = saved ? 'Removed from saved' : 'Saved';
      _toast(
        outcome == SaveOutcome.synced ? '$verb.' : '$verb offline · will sync',
      );
    } catch (_) {
      if (mounted) _toast('Couldn\'t update saved resources. Try again.');
    }
  }

  Future<void> _clearSaved() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Clear saved resources?'),
        content: const Text(
          'This removes all bookmarks. The resources stay in Browse.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final outcome = await ref.read(resourceRepositoryProvider).clearSaved();
      if (!mounted) return;
      _toast(
        outcome == SaveOutcome.synced
            ? 'Saved resources cleared.'
            : 'Cleared offline · will sync',
      );
    } catch (_) {
      if (mounted) _toast('Couldn\'t clear saved resources. Try again.');
    }
  }

  void _open(WellnessResource resource, bool saved) {
    showResourceSheet(
      context,
      resource: resource,
      saved: saved,
      onToggleSaved: () => _toggleSaved(resource, saved),
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(resourcesProvider);
    await ref.read(resourcesProvider.future);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final resources = ref.watch(resourcesProvider);
    final savedIds = ref.watch(savedResourceIdsProvider).value ?? const {};

    return ResponsivePage(
      onRefresh: _refresh,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text('Resources', style: textTheme.headlineSmall),
          ),
          const SizedBox(height: 16),
          CrisisSupportCard(
            onOpen: () => Navigator.of(context).pushNamed(AppRoutes.crisis),
          ),
          const SizedBox(height: 12),
          TabBar(
            controller: _tabs,
            tabs: [
              const Tab(text: 'Browse'),
              Tab(
                text: savedIds.isEmpty ? 'Saved' : 'Saved (${savedIds.length})',
              ),
            ],
          ),
          const SizedBox(height: 16),
          switch (resources) {
            AsyncValue(:final value?) =>
              _tabs.index == 0
                  ? _buildBrowse(value, savedIds)
                  : _buildSaved(value, savedIds),
            AsyncValue(hasError: true) => const _Message(
              icon: Icons.cloud_off_rounded,
              text: 'Couldn\'t load resources. Pull down to try again.',
            ),
            _ => const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: CircularProgressIndicator()),
            ),
          },
          const SizedBox(height: 20),
          const ResourceDisclosure(),
        ],
      ),
    );
  }

  Widget _buildBrowse(List<WellnessResource> all, Set<String> savedIds) {
    final shown = _filter == null
        ? all
        : all.where((r) => r.category == _filter).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              label: const Text('All'),
              selected: _filter == null,
              onSelected: (_) => setState(() => _filter = null),
            ),
            for (final category in ResourceCategory.values)
              ChoiceChip(
                label: Text(category.label),
                selected: _filter == category,
                onSelected: (_) => setState(
                  () => _filter = _filter == category ? null : category,
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (shown.isEmpty)
          const _Message(icon: Icons.inbox_outlined, text: 'Nothing here yet.')
        else
          _ResourceList(
            resources: shown,
            savedIds: savedIds,
            onToggleSaved: _toggleSaved,
            onOpen: _open,
          ),
      ],
    );
  }

  Widget _buildSaved(List<WellnessResource> all, Set<String> savedIds) {
    final saved = all.where((r) => savedIds.contains(r.id)).toList();
    if (saved.isEmpty) {
      return const _Message(
        icon: Icons.bookmark_border_rounded,
        text:
            'No saved resources yet. Tap the bookmark on any resource to '
            'keep it here.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResourceList(
          resources: saved,
          savedIds: savedIds,
          onToggleSaved: _toggleSaved,
          onOpen: _open,
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: _clearSaved,
            icon: const Icon(Icons.delete_sweep_outlined),
            label: const Text('Clear saved'),
          ),
        ),
      ],
    );
  }
}

class _ResourceList extends StatelessWidget {
  const _ResourceList({
    required this.resources,
    required this.savedIds,
    required this.onToggleSaved,
    required this.onOpen,
  });

  final List<WellnessResource> resources;
  final Set<String> savedIds;
  final void Function(WellnessResource, bool saved) onToggleSaved;
  final void Function(WellnessResource, bool saved) onOpen;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final resource in resources) ...[
          Builder(
            builder: (context) {
              final saved = savedIds.contains(resource.id);
              return ResourceCard(
                key: ValueKey(resource.id),
                resource: resource,
                saved: saved,
                onToggleSaved: () => onToggleSaved(resource, saved),
                onOpen: () => onOpen(resource, saved),
              );
            },
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        children: [
          Icon(icon, size: 32, color: AppTheme.secondaryText),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppTheme.secondaryText),
          ),
        ],
      ),
    );
  }
}
