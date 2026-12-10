import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/repository_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';
import '../../../core/widgets/tag_editor.dart';
import '../../../domain/models/journal_entry.dart';
import '../../../domain/models/mood_scale.dart';
import '../../../domain/repositories/journal_repository.dart';
import '../../../domain/repositories/save_outcome.dart';
import '../../../domain/services/recovered_draft.dart';
import '../../../domain/services/tag_rules.dart';
import '../../mood/presentation/mood_style.dart';

/// Screen 4 (list): entries grouped by local day with that day's mood dot,
/// searchable by tag. Swipe left to delete and long-press to edit tags; both
/// gestures are also in each entry's menu.
class JournalListScreen extends ConsumerStatefulWidget {
  const JournalListScreen({super.key});

  @override
  ConsumerState<JournalListScreen> createState() => _JournalListScreenState();
}

class _JournalListScreenState extends ConsumerState<JournalListScreen> {
  final _search = TextEditingController();
  String _query = '';

  /// Deleted here but not yet gone from the stream (a dismissed row must
  /// leave the tree at once).
  final Set<String> _hidden = {};

  /// Bumped when a failed delete restores an entry: a dismissed row cannot
  /// come back under the same key.
  final Map<String, int> _restores = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String value) {
    if (_search.text != value) _search.text = value;
    setState(() => _query = TagRules.normalize(value));
  }

  void _openEditor([String? entryId]) {
    Navigator.of(context).pushNamed(
      AppRoutes.journalEditor,
      arguments: JournalEditorArgs(entryId: entryId),
    );
  }

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirmDelete() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this entry?'),
        content: const Text(
          'It will be removed from all your devices. This can\'t be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return confirmed ?? false;
  }

  Future<void> _delete(JournalEntry entry, {bool confirmed = false}) async {
    if (!confirmed && !await _confirmDelete()) return;
    setState(() => _hidden.add(entry.id));
    try {
      await ref.read(journalRepositoryProvider).delete(entry.id);
      if (mounted) _toast('Entry deleted.');
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _hidden.remove(entry.id);
        _restores[entry.id] = (_restores[entry.id] ?? 0) + 1;
      });
      _toast('Couldn\'t delete the entry. Try again.');
    }
  }

  Future<void> _editTags(JournalEntry entry) async {
    final body = entry.body;
    if (body == null) return;
    final tags = await showTagSheet(
      context,
      initial: entry.tags,
      saveLabel: 'Save tags',
    );
    if (tags == null || listEquals(tags, entry.tags) || !mounted) return;
    try {
      final outcome = await ref
          .read(journalRepositoryProvider)
          .update(
            entry.id,
            JournalDraft(
              body: body,
              localDate: entry.localDate,
              tags: tags,
              moodRef: entry.moodRef,
            ),
            version: entry.version + 1,
          );
      if (!mounted) return;
      _toast(
        outcome == SaveOutcome.synced
            ? 'Tags saved.'
            : 'Tags saved offline · will sync',
      );
    } on JournalConflict {
      if (mounted) {
        _toast('This entry changed on another device. Try again.');
      }
    } catch (_) {
      if (mounted) _toast('Couldn\'t save the tags. Try again.');
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(journalEntriesProvider);
    final moods = ref.watch(journalMoodScoresProvider).value ?? const {};
    final today = ref.watch(todayIdProvider);
    final textTheme = Theme.of(context).textTheme;

    return ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Wraps under large text instead of overflowing.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Semantics(
                header: true,
                child: Text('Journal', style: textTheme.headlineSmall),
              ),
              FilledButton.icon(
                onPressed: _openEditor,
                icon: const Icon(Icons.add_rounded),
                label: const Text('New entry'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ...entries.when(
            skipLoadingOnReload: true,
            loading: () => const [
              Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Column(
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Loading entries…'),
                  ],
                ),
              ),
            ],
            error: (_, _) => [
              StatusCard(
                icon: Icons.cloud_off_outlined,
                title: 'Couldn\'t load your journal',
                body: 'Check your connection and try again.',
                action: OutlinedButton(
                  onPressed: () => ref.invalidate(journalEntriesProvider),
                  child: const Text('Retry'),
                ),
              ),
            ],
            data: (all) {
              final visible = [
                for (final e in all)
                  if (!_hidden.contains(e.id)) e,
              ];
              if (visible.isEmpty) {
                return const [
                  StatusCard(
                    icon: Icons.edit_note_rounded,
                    title: 'Write your first entry.',
                    body:
                        'Entries are encrypted on this device before they '
                        'are stored.',
                  ),
                ];
              }
              return [
                _SearchBar(
                  controller: _search,
                  tags: _tagsByUse(visible),
                  query: _query,
                  onChanged: _setQuery,
                ),
                const SizedBox(height: 16),
                ..._buildGroups(visible, moods, today),
              ];
            },
          ),
        ],
      ),
    );
  }

  List<Widget> _buildGroups(
    List<JournalEntry> entries,
    Map<String, int> moods,
    String today,
  ) {
    final matches = _query.isEmpty
        ? entries
        : [
            for (final e in entries)
              if (e.tags.any((t) => t.startsWith(_query))) e,
          ];
    if (matches.isEmpty) {
      return [
        StatusCard(
          icon: Icons.search_off_rounded,
          title: 'No entries tagged "$_query"',
          body: 'Try another tag, or clear the search.',
          action: OutlinedButton(
            onPressed: () => _setQuery(''),
            child: const Text('Clear search'),
          ),
        ),
      ];
    }
    // Entries arrive newest day first; keep that order within each group.
    final groups = <String, List<JournalEntry>>{};
    for (final entry in matches) {
      (groups[entry.localDate] ??= []).add(entry);
    }
    return [
      for (final MapEntry(key: day, value: dayEntries) in groups.entries) ...[
        _DayHeader(label: _dayLabel(day, today), mood: moods[day]),
        for (final entry in dayEntries)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: _EntryCard(
              entry: entry,
              dismissKey: ValueKey(
                'entry-${entry.id}-${_restores[entry.id] ?? 0}',
              ),
              onOpen: entry.canDecrypt ? () => _openEditor(entry.id) : null,
              onEditTags: entry.canDecrypt ? () => _editTags(entry) : null,
              onDelete: () => _delete(entry),
              confirmDismiss: _confirmDelete,
              onDismissed: () => _delete(entry, confirmed: true),
            ),
          ),
        const SizedBox(height: 8),
      ],
    ];
  }

  /// Tags in use, most used first.
  static List<String> _tagsByUse(List<JournalEntry> entries) {
    final counts = <String, int>{};
    for (final entry in entries) {
      for (final tag in entry.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    return counts.keys.toList()..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0 ? byCount : a.compareTo(b);
    });
  }

  static String _dayLabel(String localDate, String today) {
    final day = DateTime.tryParse(localDate);
    final now = DateTime.tryParse(today);
    if (day == null || now == null) return localDate;
    final diff = now.difference(day).inDays;
    if (diff == 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return DateFormat(day.year == now.year ? 'EEEE, MMMM d' : 'EEEE, MMMM d, y')
        .format(day);
  }
}

class _SearchBar extends StatelessWidget {
  const _SearchBar({
    required this.controller,
    required this.tags,
    required this.query,
    required this.onChanged,
  });

  final TextEditingController controller;
  final List<String> tags;
  final String query;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          onChanged: onChanged,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            labelText: 'Search by tag',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => onChanged(''),
                  ),
          ),
        ),
        if (tags.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final tag in tags.take(8))
                ChoiceChip(
                  label: Text(tag),
                  selected: query == tag,
                  onSelected: (selected) => onChanged(selected ? tag : ''),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.label, required this.mood});

  final String label;
  final int? mood;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, top: 4),
      child: Semantics(
        header: true,
        label: mood == null ? label : '$label. Mood: ${MoodScale.label(mood!)}',
        excludeSemantics: true,
        child: Row(
          children: [
            if (mood != null) ...[
              MoodDot(score: mood!),
              const SizedBox(width: 8),
            ],
            Flexible(child: Text(label, style: textTheme.titleSmall)),
            if (mood != null) ...[
              const SizedBox(width: 8),
              Text(
                MoodScale.label(mood!),
                style: textTheme.bodySmall?.copyWith(
                  color: AppTheme.secondaryText,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _EntryCard extends StatelessWidget {
  const _EntryCard({
    required this.entry,
    required this.dismissKey,
    required this.onOpen,
    required this.onEditTags,
    required this.onDelete,
    required this.confirmDismiss,
    required this.onDismissed,
  });

  final JournalEntry entry;
  final Key dismissKey;
  final VoidCallback? onOpen;
  final VoidCallback? onEditTags;
  final VoidCallback onDelete;
  final Future<bool> Function() confirmDismiss;
  final VoidCallback onDismissed;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final recovered = RecoveredDraft.isRecovered(entry);
    return Dismissible(
      key: dismissKey,
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => confirmDismiss(),
      onDismissed: (_) => onDismissed(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: AppTheme.crisisSurface,
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline, color: AppTheme.error),
            SizedBox(width: 8),
            Text('Delete', style: TextStyle(color: AppTheme.error)),
          ],
        ),
      ),
      child: Card(
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onOpen,
          onLongPress: onEditTags,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 4, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (recovered || entry.syncPending || !entry.canDecrypt)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 6),
                          child: Wrap(
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              if (recovered)
                                const _Badge(
                                  icon: Icons.call_split_rounded,
                                  label: 'Recovered draft',
                                  color: AppTheme.warning,
                                ),
                              if (entry.syncPending)
                                const _Badge(
                                  icon: Icons.cloud_upload_outlined,
                                  label: 'Saved offline · will sync',
                                  color: AppTheme.warning,
                                ),
                              if (!entry.canDecrypt)
                                const _Badge(
                                  icon: Icons.lock_outline,
                                  label: 'Locked',
                                  color: AppTheme.secondaryText,
                                ),
                            ],
                          ),
                        ),
                      Text(
                        _preview(entry),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodyMedium,
                      ),
                      if (entry.tags.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          entry.tags.map((t) => '#$t').join('  '),
                          style: textTheme.bodySmall?.copyWith(
                            color: AppTheme.periwinkle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Entry options',
                  onSelected: (value) =>
                      value == 'tags' ? onEditTags?.call() : onDelete(),
                  itemBuilder: (_) => [
                    PopupMenuItem(
                      value: 'tags',
                      enabled: onEditTags != null,
                      child: const Text('Edit tags'),
                    ),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _preview(JournalEntry entry) {
    var body = entry.body;
    if (body == null) return 'Locked: can\'t be decrypted on this device.';
    if (RecoveredDraft.isRecovered(entry)) {
      final start = body.indexOf('\n\n');
      if (start != -1) body = body.substring(start + 2);
    }
    return body.trim().replaceAll(RegExp(r'\s+'), ' ');
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            label,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: color),
          ),
        ),
      ],
    );
  }
}
