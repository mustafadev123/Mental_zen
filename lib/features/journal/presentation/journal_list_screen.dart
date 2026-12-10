import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../core/widgets/status_card.dart';
import '../../../data/repositories/shared_preferences_journal_repository.dart';
import '../../../domain/models/journal_entry.dart';

/// Screen 4 (list): entries grouped by date. The editor is a separate route.
class JournalListScreen extends StatefulWidget {
  const JournalListScreen({super.key});

  @override
  State<JournalListScreen> createState() => _JournalListScreenState();
}

class _JournalListScreenState extends State<JournalListScreen> {
  final _repository = SharedPreferencesJournalRepository(
    SharedPreferencesAsync(),
  );
  List<JournalEntry> _entries = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final entries = await _repository.getAll();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  Future<void> _openEditor([String? entryId]) async {
    await Navigator.of(context).pushNamed(
      AppRoutes.journalEditor,
      arguments: JournalEditorArgs(entryId: entryId),
    );
    if (mounted) await _load();
  }

  Future<void> _delete(JournalEntry entry) async {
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
    await _repository.delete(entry.id);
    if (!mounted) return;
    setState(() => _entries.removeWhere((item) => item.id == entry.id));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Journal', style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 16),
          if (_entries.isEmpty)
            const StatusCard(
              icon: Icons.edit_note_rounded,
              title: 'Write your first entry.',
              body: 'Entries are encrypted on this device before they are stored.',
            )
          else
            for (final entry in _entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Card(
                  child: ListTile(
                    leading: const Icon(Icons.lock_rounded),
                    title: Text(entry.localDate),
                    subtitle: const Text('Encrypted entry'),
                    onTap: () => _openEditor(entry.id),
                    trailing: IconButton(
                      tooltip: 'Delete entry',
                      onPressed: () => _delete(entry),
                      icon: const Icon(Icons.delete_outline),
                    ),
                  ),
                ),
              ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _openEditor,
            icon: const Icon(Icons.add_rounded),
            label: const Text('New entry'),
          ),
        ],
      ),
    );
  }
}
