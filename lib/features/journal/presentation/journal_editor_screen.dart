import 'dart:async';

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/providers/core_providers.dart';
import '../../../core/providers/repository_providers.dart';
import '../../../core/providers/telemetry_providers.dart';
import '../../../core/routing/app_routes.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/tag_editor.dart';
import '../../../domain/models/journal_entry.dart';
import '../../../domain/models/mood_scale.dart';
import '../../../domain/repositories/journal_repository.dart';
import '../../../domain/repositories/save_outcome.dart';
import '../../../domain/services/clock.dart';
import '../../../domain/services/journal_validator.dart';
import '../../../domain/services/recovered_draft.dart';
import '../../../domain/services/telemetry.dart';
import '../../mood/presentation/mood_style.dart';

enum SaveStatus { idle, unsaved, saving, saved, savedOffline, failed }

/// Screen 4 (editor): distraction-free writing for a new entry or the entry
/// id it receives. Autosaves within 5 seconds of a change, when leaving the
/// editor and when the app goes to the background. A failed save keeps the
/// text and offers Retry; a conflict keeps the newest stored version and
/// saves this text as a recovered-draft copy.
class JournalEditorScreen extends ConsumerStatefulWidget {
  const JournalEditorScreen({super.key, required this.args});

  static const autosaveDelay = Duration(seconds: 5);

  final JournalEditorArgs args;

  @override
  ConsumerState<JournalEditorScreen> createState() =>
      _JournalEditorScreenState();
}

class _JournalEditorScreenState extends ConsumerState<JournalEditorScreen> {
  final _controller = TextEditingController();
  late final AppLifecycleListener _lifecycle;
  Timer? _autosave;
  StreamSubscription<JournalEntry?>? _remote;
  Future<void>? _inFlight;

  String? _id;
  int _version = 0;
  String? _localDate;
  List<String> _tags = const [];
  String? _moodRef;

  /// What is stored (or queued offline); the editor is dirty when it differs.
  String _savedBody = '';
  List<String> _savedTags = const [];

  SaveStatus _status = SaveStatus.idle;
  bool _loading = false;
  String? _loadError;
  String? _saveError;

  /// Deleted or discarded: nothing may be saved any more.
  bool _discarded = false;

  /// Shown after a conflict, with the recovered copy's id if there is one.
  String? _notice;
  String? _recoveredId;

  @override
  void initState() {
    super.initState();
    // Backgrounding flushes the draft (the app lock covers the screen).
    _lifecycle = AppLifecycleListener(onHide: _flush);
    _id = widget.args.entryId;
    final prompt = widget.args.prefilledPrompt;
    if (prompt != null) {
      // Pre-filling never saves anything by itself: the prompt is the
      // baseline, and only the user's own writing makes the entry dirty.
      _controller.text = 'Prompt: $prompt\n\n';
      _savedBody = _controller.text;
    }
    if (_id != null) {
      _loading = true;
      _load(_id!);
    }
  }

  @override
  void dispose() {
    _autosave?.cancel();
    _remote?.cancel();
    _lifecycle.dispose();
    _controller.dispose();
    super.dispose();
  }

  bool get _dirty =>
      !_discarded &&
      (_controller.text != _savedBody || !listEquals(_tags, _savedTags));

  void _set(VoidCallback change) {
    if (mounted) setState(change);
  }

  Future<void> _load(String id) async {
    try {
      final entry = await ref.read(journalRepositoryProvider).watch(id).first;
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (entry == null || !entry.canDecrypt) {
          _loadError = entry == null
              ? 'This entry no longer exists.'
              : 'This entry can\'t be decrypted on this device.';
          return;
        }
        _adopt(entry);
        _status = entry.syncPending
            ? SaveStatus.savedOffline
            : SaveStatus.saved;
      });
      _listenRemote(id);
    } catch (_) {
      _set(() {
        _loading = false;
        _loadError = 'Couldn\'t load this entry.';
      });
    }
  }

  void _adopt(JournalEntry entry) {
    _controller.text = entry.body!;
    _savedBody = entry.body!;
    _version = entry.version;
    _localDate = entry.localDate;
    _tags = entry.tags;
    _savedTags = entry.tags;
    _moodRef = entry.moodRef;
  }

  /// A newer version saved elsewhere replaces the text only when there are
  /// no local edits; otherwise the next save reports the conflict.
  void _listenRemote(String id) {
    _remote?.cancel();
    _remote = ref.read(journalRepositoryProvider).watch(id).listen((entry) {
      if (!mounted ||
          entry == null ||
          entry.syncPending ||
          !entry.canDecrypt ||
          entry.version <= _version ||
          _status == SaveStatus.saving ||
          _dirty) {
        return;
      }
      setState(() {
        _adopt(entry);
        _status = SaveStatus.saved;
      });
    }, onError: (Object _) {});
  }

  void _markChanged() {
    if (!_dirty) return;
    setState(() => _status = SaveStatus.unsaved);
    // At most 5 seconds after the first unsaved change, even while typing.
    if (_autosave?.isActive != true) {
      _autosave = Timer(JournalEditorScreen.autosaveDelay, _save);
    }
  }

  void _flush() {
    if (_dirty && _controller.text.trim().isNotEmpty) _save();
  }

  /// Saves run one after another, so an autosave and the save on leaving
  /// can never create the same new entry twice. Dependencies are read now:
  /// the save may finish after the editor has closed.
  Future<void> _save() {
    _autosave?.cancel();
    final deps = _SaveDeps(
      repository: ref.read(journalRepositoryProvider),
      clock: ref.read(clockProvider),
      today: ref.read(todayIdProvider),
      analytics: ref.read(analyticsProvider),
    );
    final moodOfDay = ref
        .read(checkInForDayProvider(_localDate ?? deps.today))
        .value;
    final previous = _inFlight ?? Future<void>.value();
    return _inFlight = previous.then(
      (_) => _saveNow(deps, moodOfDay?.localDate),
    );
  }

  Future<void> _saveNow(_SaveDeps deps, String? moodOfDay) async {
    final body = _controller.text;
    if (_discarded || body.trim().isEmpty) return;
    if (!_dirty && _id != null) return;

    final localDate = _localDate ?? deps.today;
    final draft = JournalDraft(
      body: body,
      localDate: localDate,
      tags: _tags,
      moodRef: _moodRef ?? moodOfDay,
    );
    final invalid = JournalValidator.validate(draft, today: deps.clock.now());
    if (invalid != null) {
      _set(() {
        _status = SaveStatus.failed;
        _saveError = invalid;
      });
      return;
    }

    _set(() => _status = SaveStatus.saving);
    try {
      final SaveOutcome outcome;
      final id = _id;
      if (id == null) {
        final newId = deps.repository.newId();
        outcome = await deps.repository.create(newId, draft);
        deps.analytics.log(AppEvent.journalEntryCreated);
        _id = newId;
        _version = 1;
        if (mounted) _listenRemote(newId);
      } else {
        outcome = await deps.repository.update(
          id,
          draft,
          version: _version + 1,
        );
        _version++;
      }
      _savedBody = draft.body;
      _savedTags = draft.tags;
      _localDate = localDate;
      _moodRef = draft.moodRef;
      _set(() {
        _saveError = null;
        _status = outcome == SaveOutcome.synced
            ? SaveStatus.saved
            : SaveStatus.savedOffline;
      });
      // Typed more while the save was running.
      if (mounted && _dirty) _markChanged();
    } on JournalConflict catch (conflict) {
      await _recover(deps, draft, conflict.current);
    } catch (_) {
      // The text stays in the editor so nothing is lost.
      _set(() {
        _status = SaveStatus.failed;
        _saveError = 'Couldn\'t save. Your text is kept.';
      });
    }
  }

  /// Conflict: keep the newest stored version and save this text as a
  /// separate recovered-draft entry.
  Future<void> _recover(
    _SaveDeps deps,
    JournalDraft draft,
    JournalEntry? current,
  ) async {
    final copy = RecoveredDraft.from(draft, deps.clock.now());
    final copyId = deps.repository.newId();
    try {
      await deps.repository.create(copyId, copy);
    } catch (_) {
      _set(() {
        _status = SaveStatus.failed;
        _saveError = 'Couldn\'t save. Your text is kept.';
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      if (current != null && current.canDecrypt) {
        _adopt(current);
        _recoveredId = copyId;
        _notice =
            'This entry changed on another device. The newest version is '
            'shown, and your text was saved as a recovered draft.';
      } else {
        // Deleted elsewhere: carry on in the recovered copy.
        _id = copyId;
        _version = 1;
        _controller.text = copy.body;
        _savedBody = copy.body;
        _savedTags = copy.tags;
        _recoveredId = null;
        _notice =
            'This entry was deleted on another device. Your text was saved '
            'as a recovered draft.';
      }
      _saveError = null;
      _status = SaveStatus.saved;
    });
    _listenRemote(_id!);
  }

  Future<void> _editTags() async {
    final tags = await showTagSheet(context, initial: _tags);
    if (tags == null || !mounted) return;
    setState(() => _tags = tags);
    _markChanged();
  }

  Future<void> _delete() async {
    final isNew = _id == null;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(isNew ? 'Discard this entry?' : 'Delete this entry?'),
        content: Text(
          isNew
              ? 'What you wrote will not be saved.'
              : 'It will be removed from all your devices. This can\'t be '
                    'undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppTheme.error),
            onPressed: () => Navigator.pop(context, true),
            child: Text(isNew ? 'Discard' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    _autosave?.cancel();
    _discarded = true;
    final repository = ref.read(journalRepositoryProvider);
    await (_inFlight ?? Future<void>.value());
    final id = _id;
    if (id != null) {
      try {
        await repository.delete(id);
      } catch (_) {
        _discarded = false;
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Couldn\'t delete. Try again.')),
          );
        }
        return;
      }
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final String localDate = _localDate ?? ref.watch<String>(todayIdProvider);
    final mood = ref.watch(checkInForDayProvider(localDate)).value;

    return PopScope(
      onPopInvokedWithResult: (didPop, _) {
        // Leaving the editor flushes the draft (navigation map).
        if (didPop) _flush();
      },
      child: Scaffold(
        appBar: AppBar(
          title: _StatusPill(status: _status),
          centerTitle: false,
          actions: [
            if (_loadError == null && !_loading)
              PopupMenuButton<String>(
                tooltip: 'More options',
                onSelected: (value) => switch (value) {
                  'tags' => _editTags(),
                  'crisis' => Navigator.of(context).pushNamed(AppRoutes.crisis),
                  _ => _delete(),
                },
                itemBuilder: (_) => [
                  const PopupMenuItem(value: 'tags', child: Text('Edit tags')),
                  const PopupMenuItem(
                    value: 'crisis',
                    child: Text('Crisis support'),
                  ),
                  PopupMenuItem(
                    value: 'delete',
                    child: Text(_id == null ? 'Discard' : 'Delete entry'),
                  ),
                ],
              ),
          ],
        ),
        body: SafeArea(child: _buildBody(context, localDate, mood?.score)),
      ),
    );
  }

  Widget _buildBody(BuildContext context, String localDate, int? moodScore) {
    final textTheme = Theme.of(context).textTheme;
    if (_loading) {
      return const Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(),
            SizedBox(height: 12),
            Text('Decrypting entry…'),
          ],
        ),
      );
    }
    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_loadError!, textAlign: TextAlign.center),
        ),
      );
    }
    // Landscape / wide: tags move to a side panel beside the text.
    final size = MediaQuery.sizeOf(context);
    final sidePanel =
        size.width >= 720 ||
        (MediaQuery.orientationOf(context) == Orientation.landscape &&
            size.width >= 560);
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: sidePanel ? 1100 : 720),
        child: sidePanel
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _buildWriting(
                      context,
                      localDate,
                      moodScore,
                      showTags: false,
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  SizedBox(
                    width: 300,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            header: true,
                            child: Text('Tags', style: textTheme.titleMedium),
                          ),
                          const SizedBox(height: 12),
                          TagEditor(
                            tags: _tags,
                            onChanged: (tags) {
                              setState(() => _tags = tags);
                              _markChanged();
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : _buildWriting(context, localDate, moodScore, showTags: true),
      ),
    );
  }

  Widget _buildWriting(
    BuildContext context,
    String localDate,
    int? moodScore, {
    required bool showTags,
  }) {
    final textTheme = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_notice != null) ...[
            _NoticeCard(
              message: _notice!,
              onOpen: _recoveredId == null
                  ? null
                  : () => Navigator.of(context).pushReplacementNamed(
                      AppRoutes.journalEditor,
                      arguments: JournalEditorArgs(entryId: _recoveredId),
                    ),
              onDismiss: () => setState(() => _notice = null),
            ),
            const SizedBox(height: 12),
          ],
          Row(
            children: [
              Flexible(
                child: Text(
                  _formatDay(localDate),
                  style: textTheme.titleMedium?.copyWith(
                    color: AppTheme.secondaryText,
                  ),
                ),
              ),
              if (moodScore != null) ...[
                const SizedBox(width: 10),
                MoodDot(score: moodScore),
                const SizedBox(width: 6),
                Text(
                  MoodScale.label(moodScore),
                  style: textTheme.bodySmall?.copyWith(
                    color: AppTheme.secondaryText,
                  ),
                ),
              ],
            ],
          ),
          Expanded(
            child: TextField(
              controller: _controller,
              maxLength: JournalValidator.maxBodyLength,
              maxLines: null,
              expands: true,
              textAlignVertical: TextAlignVertical.top,
              onChanged: (_) => _markChanged(),
              style: textTheme.bodyLarge?.copyWith(height: 1.5),
              decoration: const InputDecoration(
                hintText: 'Write privately…',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          if (showTags) _TagsRow(tags: _tags, onEdit: _editTags),
          if (_saveError != null) ...[
            const SizedBox(height: 8),
            Semantics(
              liveRegion: true,
              child: Text(
                _saveError!,
                style: const TextStyle(color: AppTheme.error),
              ),
            ),
          ],
          if (_status == SaveStatus.failed) ...[
            const SizedBox(height: 8),
            FilledButton(onPressed: _save, child: const Text('Retry')),
          ],
        ],
      ),
    );
  }

  static String _formatDay(String localDate) {
    final day = DateTime.tryParse(localDate);
    return day == null ? localDate : DateFormat('EEEE, MMMM d').format(day);
  }
}

class _SaveDeps {
  const _SaveDeps({
    required this.repository,
    required this.clock,
    required this.today,
    required this.analytics,
  });

  final JournalRepository repository;
  final Clock clock;
  final String today;
  final AppAnalytics analytics;
}

/// Autosave status (Saving, Saved, Saved offline, …) as a pill.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final SaveStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (status) {
      SaveStatus.idle => (
        'New entry',
        Icons.edit_outlined,
        AppTheme.secondaryText,
      ),
      SaveStatus.unsaved => (
        'Unsaved',
        Icons.circle_outlined,
        AppTheme.secondaryText,
      ),
      SaveStatus.saving => ('Saving…', Icons.sync_rounded, AppTheme.periwinkle),
      SaveStatus.saved => ('Saved', Icons.check_rounded, AppTheme.mint),
      SaveStatus.savedOffline => (
        'Saved offline',
        Icons.cloud_upload_outlined,
        AppTheme.warning,
      ),
      SaveStatus.failed => ('Save failed', Icons.error_outline, AppTheme.error),
    };
    return Semantics(
      liveRegion: true,
      label: 'Save status: $label',
      excludeSemantics: true,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium
                    ?.copyWith(color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TagsRow extends StatelessWidget {
  const _TagsRow({required this.tags, required this.onEdit});

  final List<String> tags;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        const Icon(
          Icons.sell_outlined,
          size: 18,
          color: AppTheme.secondaryText,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: tags.isEmpty
              ? Text(
                  'No tags',
                  style: Theme.of(context).textTheme.bodySmall
                      ?.copyWith(color: AppTheme.secondaryText),
                )
              : Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final tag in tags)
                      Chip(
                        label: Text(tag),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
        ),
        TextButton(
          onPressed: onEdit,
          child: Text(tags.isEmpty ? 'Add tags' : 'Edit tags'),
        ),
      ],
    );
  }
}

class _NoticeCard extends StatelessWidget {
  const _NoticeCard({
    required this.message,
    required this.onDismiss,
    this.onOpen,
  });

  final String message;
  final VoidCallback onDismiss;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppTheme.surfaceHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.call_split_rounded, color: AppTheme.warning),
                const SizedBox(width: 12),
                Expanded(
                  child: Semantics(liveRegion: true, child: Text(message)),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.end,
              children: [
                TextButton(onPressed: onDismiss, child: const Text('Dismiss')),
                if (onOpen != null)
                  TextButton(
                    onPressed: onOpen,
                    child: const Text('Open recovered draft'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
