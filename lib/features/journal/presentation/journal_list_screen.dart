import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/repository_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';
import '../../../domain/models/journal_entry.dart';

/// Screen 4 (list): entries from Firestore, newest day first. The editor is
/// a separate route that receives the entry id.
class JournalListScreen extends ConsumerWidget {
  const JournalListScreen({super.key});

  void _openEditor(BuildContext context, [String? entryId]) {
    Navigator.of(context).pushNamed(
      AppRoutes.journalEditor,
      arguments: JournalEditorArgs(entryId: entryId),
    );
  }

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    JournalEntry entry,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete journal entry?'),
        content: const Text('This action cannot be undone.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(journalRepositoryProvider).delete(entry.id);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entries = ref.watch(journalEntriesProvider);
    return ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Journal', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          ...entries.when(
            loading: () => const [
              Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Loading entries',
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
            data: (list) => list.isEmpty
                ? const [
                    StatusCard(
                      icon: Icons.edit_note_rounded,
                      title: 'Write your first entry.',
                      body:
                          'Entries are encrypted on this device before they '
                          'are stored.',
                    ),
                  ]
                : [
                    for (final entry in list)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Card(
                          child: ListTile(
                            title: Text(entry.localDate),
                            subtitle: Text(
                              _preview(entry),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            leading: entry.syncPending
                                ? const Tooltip(
                                    message: 'Saved offline · will sync',
                                    child: Icon(
                                      Icons.cloud_upload_outlined,
                                      color: AppTheme.warning,
                                    ),
                                  )
                                : null,
                            onTap: entry.canDecrypt
                                ? () => _openEditor(context, entry.id)
                                : null,
                            trailing: IconButton(
                              tooltip: 'Delete entry',
                              onPressed: () => _delete(context, ref, entry),
                              icon: const Icon(Icons.delete_outline),
                            ),
                          ),
                        ),
                      ),
                  ],
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () => _openEditor(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New entry'),
          ),
        ],
      ),
    );
  }

  static String _preview(JournalEntry entry) {
    final body = entry.body;
    if (body == null) return 'Locked: can\'t be decrypted on this device.';
    return body.trim().replaceAll(RegExp(r'\s+'), ' ');
  }
}
