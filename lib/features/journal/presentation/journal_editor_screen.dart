import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/repository_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../domain/models/journal_entry.dart';
import '../../../domain/repositories/save_outcome.dart';
import '../../../domain/services/journal_validator.dart';

enum _SaveStatus { idle, unsaved, saving, saved, savedOffline, failed }

/// Screen 4 (editor): receives an entry id, or none for a new entry.
/// Autosaves 5 seconds after typing stops and when leaving the editor.
class JournalEditorScreen extends ConsumerStatefulWidget {
  const JournalEditorScreen({super.key, required this.args});

  final JournalEditorArgs args;

  @override
  ConsumerState<JournalEditorScreen> createState() =>
      _JournalEditorScreenState();
}

class _JournalEditorScreenState extends ConsumerState<JournalEditorScreen> {
  final _controller = TextEditingController();
  Timer? _autosave;
  String? _id;
  int _version = 0;
  String? _localDate;
  List<String> _tags = const [];
  String? _moodRef;
  _SaveStatus _status = _SaveStatus.idle;
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _id = widget.args.entryId;
    final prompt = widget.args.prefilledPrompt;
    if (prompt != null) _controller.text = 'Prompt: $prompt\n\n';
    if (_id != null) {
      _loading = true;
      _load(_id!);
    }
  }

  Future<void> _load(String id) async {
    try {
      // First value from the stream (offline cache first). Reading an
      // auto-disposed provider's future from here could be disposed mid-wait.
      final entry = await ref.read(journalRepositoryProvider).watch(id).first;
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (entry == null || !entry.canDecrypt) {
          _error = 'This entry can\'t be opened on this device.';
          return;
        }
        _controller.text = entry.body!;
        _version = entry.version;
        _localDate = entry.localDate;
        _tags = entry.tags;
        _moodRef = entry.moodRef;
        _status = entry.syncPending
            ? _SaveStatus.savedOffline
            : _SaveStatus.saved;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Couldn\'t load this entry.';
      });
    }
  }

  void _onChanged(String _) {
    _autosave?.cancel();
    setState(() => _status = _SaveStatus.unsaved);
    _autosave = Timer(const Duration(seconds: 5), _save);
  }

  Future<void>? _inFlight;

  /// Saves run one after another, so an autosave and the save on leaving
  /// can never create the same new entry twice.
  Future<void> _save() {
    _autosave?.cancel();
    final previous = _inFlight ?? Future<void>.value();
    return _inFlight = previous.then((_) => _saveNow());
  }

  Future<void> _saveNow() async {
    if (_controller.text.trim().isEmpty) return;
    final now = ref.read(clockProvider).now();
    final draft = JournalDraft(
      body: _controller.text,
      localDate: _localDate ?? ref.read(todayIdProvider),
      tags: _tags,
      moodRef: _moodRef,
    );
    final invalid = JournalValidator.validate(draft, today: now);
    if (invalid != null) {
      setState(() {
        _status = _SaveStatus.failed;
        _error = invalid;
      });
      return;
    }
    if (mounted) setState(() => _status = _SaveStatus.saving);
    final repo = ref.read(journalRepositoryProvider);
    try {
      final SaveOutcome outcome;
      final id = _id;
      if (id == null) {
        final newId = repo.newId();
        outcome = await repo.create(newId, draft);
        _id = newId;
        _version = 1;
      } else {
        outcome = await repo.update(id, draft, version: _version + 1);
        _version++;
      }
      _localDate = draft.localDate;
      if (!mounted) return;
      setState(() {
        _error = null;
        _status = outcome == SaveOutcome.synced
            ? _SaveStatus.saved
            : _SaveStatus.savedOffline;
      });
    } catch (_) {
      // The text stays in the editor so nothing is lost.
      if (!mounted) return;
      setState(() => _status = _SaveStatus.failed);
    }
  }

  String get _statusLabel => switch (_status) {
    _SaveStatus.idle => '',
    _SaveStatus.unsaved => 'Unsaved',
    _SaveStatus.saving => 'Saving…',
    _SaveStatus.saved => 'Saved',
    _SaveStatus.savedOffline => 'Saved offline',
    _SaveStatus.failed => 'Save failed',
  };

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
        if (didPop && _status == _SaveStatus.unsaved) _save();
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
                    _statusLabel,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: _status == _SaveStatus.failed
                          ? AppTheme.error
                          : AppTheme.mint,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        body: SafeArea(
          child: _loading
              ? const Center(
                  child: CircularProgressIndicator(
                    semanticsLabel: 'Decrypting entry',
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                  child: Column(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _controller,
                          maxLength: JournalValidator.maxBodyLength,
                          maxLines: null,
                          expands: true,
                          textAlignVertical: TextAlignVertical.top,
                          onChanged: _onChanged,
                          decoration: const InputDecoration(
                            hintText: 'Write privately…',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                        ),
                      ),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Text(
                            _error!,
                            style: const TextStyle(color: AppTheme.error),
                          ),
                        ),
                      if (_status == _SaveStatus.failed)
                        FilledButton(
                          onPressed: _save,
                          child: const Text('Retry'),
                        ),
                    ],
                  ),
                ),
        ),
      ),
    );
  }
}
