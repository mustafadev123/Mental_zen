import 'package:material_ui/material_ui.dart';

import '../../domain/services/tag_rules.dart';

/// Suggested tag chips plus a field for custom tags. Enforces [TagRules]:
/// at most five tags of 1–20 characters, stored lower-case, no duplicates.
/// The parent owns the list; changes arrive through [onChanged].
class TagEditor extends StatefulWidget {
  const TagEditor({
    super.key,
    required this.tags,
    required this.onChanged,
    this.enabled = true,
  });

  final List<String> tags;
  final ValueChanged<List<String>> onChanged;
  final bool enabled;

  @override
  State<TagEditor> createState() => _TagEditorState();
}

class _TagEditorState extends State<TagEditor> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _toggle(String tag) {
    final tags = List.of(widget.tags);
    if (tags.contains(tag)) {
      tags.remove(tag);
    } else if (tags.length >= TagRules.maxTags) {
      setState(() => _error = 'Choose no more than five tags.');
      return;
    } else {
      tags.add(tag);
    }
    setState(() => _error = null);
    widget.onChanged(tags);
  }

  void _addCustom() {
    final tag = TagRules.normalize(_controller.text);
    if (tag.isEmpty) return;
    if (widget.tags.contains(tag)) {
      _controller.clear();
      return;
    }
    final error = TagRules.validate([...widget.tags, tag]);
    setState(() => _error = error);
    if (error != null) return;
    _controller.clear();
    widget.onChanged([...widget.tags, tag]);
  }

  @override
  Widget build(BuildContext context) {
    final custom = widget.tags.where((t) => !TagRules.suggested.contains(t));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in [...TagRules.suggested, ...custom])
              FilterChip(
                label: Text(tag),
                selected: widget.tags.contains(tag),
                onSelected: widget.enabled ? (_) => _toggle(tag) : null,
              ),
          ],
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _controller,
          enabled: widget.enabled,
          maxLength: TagRules.maxLength,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _addCustom(),
          decoration: InputDecoration(
            labelText: 'Add your own tag',
            counterText: '',
            errorText: _error,
            suffixIcon: IconButton(
              tooltip: 'Add tag',
              icon: const Icon(Icons.add_rounded),
              onPressed: widget.enabled ? _addCustom : null,
            ),
          ),
        ),
      ],
    );
  }
}

/// A bottom sheet for choosing tags. Resolves to the new list, or null if
/// dismissed.
Future<List<String>?> showTagSheet(
  BuildContext context, {
  required List<String> initial,
  String title = 'Edit tags',
  String saveLabel = 'Done',
}) {
  return showModalBottomSheet<List<String>>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    // useSafeArea pads only the top; keep actions above the nav bar.
    builder: (context) => SafeArea(
      top: false,
      child: _TagSheet(initial: initial, title: title, saveLabel: saveLabel),
    ),
  );
}

class _TagSheet extends StatefulWidget {
  const _TagSheet({
    required this.initial,
    required this.title,
    required this.saveLabel,
  });

  final List<String> initial;
  final String title;
  final String saveLabel;

  @override
  State<_TagSheet> createState() => _TagSheetState();
}

class _TagSheetState extends State<_TagSheet> {
  late List<String> _tags = List.of(widget.initial);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              header: true,
              child: Text(
                widget.title,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
            ),
            const SizedBox(height: 16),
            TagEditor(
              tags: _tags,
              onChanged: (tags) => setState(() => _tags = tags),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(_tags),
              child: Text(widget.saveLabel),
            ),
          ],
        ),
      ),
    );
  }
}
