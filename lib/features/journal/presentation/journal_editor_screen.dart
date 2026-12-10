import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../../core/routing/app_routes.dart';
import '../../../core/security/journal_encryption.dart';
import '../../../data/repositories/shared_preferences_journal_repository.dart';
import '../../../domain/models/journal_entry.dart';
import '../../../domain/services/mood_validator.dart';

/// Screen 4 (editor): distraction-free editor. Receives an entry id, or none
/// for a new entry.
class JournalEditorScreen extends StatefulWidget {
  const JournalEditorScreen({super.key, required this.args});

  final JournalEditorArgs args;

  @override
  State<JournalEditorScreen> createState() => _JournalEditorScreenState();
}

class _JournalEditorScreenState extends State<JournalEditorScreen> {
  final _controller = TextEditingController();
  final _encryption = JournalEncryptionService();
  final _repository = SharedPreferencesJournalRepository(
    SharedPreferencesAsync(),
  );
  Timer? _autosave;
  JournalEntry? _entry;
  String _status = 'Ready';

  @override
  void initState() {
    super.initState();
    final prompt = widget.args.prefilledPrompt;
    if (prompt != null) _controller.text = 'Prompt: $prompt\n\n';
    _load();
  }

  Future<void> _load() async {
    final id = widget.args.entryId;
    if (id == null) return;
    setState(() => _status = 'Decrypting…');
    final entries = await _repository.getAll();
    final match = entries.where((entry) => entry.id == id).firstOrNull;
    if (match == null) {
      if (mounted) setState(() => _status = 'Entry not found');
      return;
    }
    final text = await _encryption.decrypt(
      EncryptedJournalBody(
        ciphertext: match.ciphertext,
        nonce: match.nonce,
        authenticationTag: match.authenticationTag,
        encryptionVersion: match.encryptionVersion,
      ),
    );
    if (!mounted) return;
    setState(() {
      _entry = match;
      _controller.text = text;
      _status = 'Saved';
    });
  }

  void _scheduleAutosave() {
    _autosave?.cancel();
    setState(() => _status = 'Unsaved');
    _autosave = Timer(const Duration(seconds: 5), _save);
  }

  Future<void> _save() async {
    _autosave?.cancel();
    if (_controller.text.trim().isEmpty) return;
    setState(() => _status = 'Saving…');
    try {
      final encrypted = await _encryption.encrypt(_controller.text);
      final now = DateTime.now();
      final previous = _entry;
      final entry = JournalEntry(
        id: previous?.id ?? const Uuid().v4(),
        ciphertext: encrypted.ciphertext,
        nonce: encrypted.nonce,
        authenticationTag: encrypted.authenticationTag,
        encryptionVersion: encrypted.encryptionVersion,
        tags: previous?.tags ?? const [],
        localDate: previous?.localDate ?? MoodValidator.dateId(now),
        createdAt: previous?.createdAt ?? now,
        updatedAt: now,
        version: (previous?.version ?? 0) + 1,
      );
      await _repository.save(entry);
      if (!mounted) return;
      setState(() {
        _entry = entry;
        _status = 'Saved';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = 'Save failed');
    }
  }

  @override
  void dispose() {
    _autosave?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        // Leaving the editor flushes the draft (navigation map).
        if (didPop && _status == 'Unsaved') _save();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Journal'),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Center(
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _status,
                    style: Theme.of(context).textTheme.labelMedium,
                  ),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
            child: Column(
              children: [
                Expanded(
                  child: TextField(
                    controller: _controller,
                    maxLength: 10000,
                    maxLines: null,
                    expands: true,
                    textAlignVertical: TextAlignVertical.top,
                    onChanged: (_) => _scheduleAutosave(),
                    decoration: const InputDecoration(
                      hintText: 'Write privately…',
                      filled: false,
                      border: InputBorder.none,
                      enabledBorder: InputBorder.none,
                      focusedBorder: InputBorder.none,
                    ),
                  ),
                ),
                if (_status == 'Save failed')
                  FilledButton(onPressed: _save, child: const Text('Retry')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
