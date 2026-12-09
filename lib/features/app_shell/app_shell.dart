import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../data/services/resource_catalog.dart';
import '../../data/repositories/shared_preferences_mood_repository.dart';
import '../../data/repositories/shared_preferences_journal_repository.dart';
import '../../core/security/journal_encryption.dart';
import '../../domain/models/mood_check_in.dart';
import '../../domain/models/journal_entry.dart';
import '../../domain/services/mood_validator.dart';

class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _selectedIndex = 0;

  static const _destinations = [
    NavigationDestination(
      icon: Icon(Icons.today_outlined),
      selectedIcon: Icon(Icons.today_rounded),
      label: 'Today',
    ),
    NavigationDestination(
      icon: Icon(Icons.book_outlined),
      selectedIcon: Icon(Icons.book_rounded),
      label: 'Journal',
    ),
    NavigationDestination(
      icon: Icon(Icons.insights_outlined),
      selectedIcon: Icon(Icons.insights_rounded),
      label: 'Insights',
    ),
    NavigationDestination(
      icon: Icon(Icons.favorite_border_rounded),
      selectedIcon: Icon(Icons.favorite_rounded),
      label: 'Resources',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final isWide = MediaQuery.sizeOf(context).width >= 800;
    final screens = [
      const _TodayPage(),
      const _JournalPage(),
      const _InsightsPage(),
      const _ResourcesPage(),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mental Zen'),
        actions: [
          IconButton(
            tooltip: 'Profile and privacy',
            onPressed: _showProfileMenu,
            icon: const Icon(Icons.person_outline_rounded),
          ),
        ],
      ),
      body: Row(
        children: [
          if (isWide)
            NavigationRail(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) {
                setState(() => _selectedIndex = index);
              },
              labelType: NavigationRailLabelType.all,
              destinations: const [
                NavigationRailDestination(
                  icon: Icon(Icons.today_outlined),
                  selectedIcon: Icon(Icons.today_rounded),
                  label: Text('Today'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.book_outlined),
                  selectedIcon: Icon(Icons.book_rounded),
                  label: Text('Journal'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.insights_outlined),
                  selectedIcon: Icon(Icons.insights_rounded),
                  label: Text('Insights'),
                ),
                NavigationRailDestination(
                  icon: Icon(Icons.favorite_border_rounded),
                  selectedIcon: Icon(Icons.favorite_rounded),
                  label: Text('Resources'),
                ),
              ],
            ),
          Expanded(
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: screens[_selectedIndex],
            ),
          ),
        ],
      ),
      bottomNavigationBar: isWide
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: (index) {
                setState(() => _selectedIndex = index);
              },
              destinations: _destinations,
            ),
    );
  }

  Future<void> _showProfileMenu() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.settings_outlined),
                title: const Text('Settings'),
                subtitle: const Text('Dark-first display is active'),
                onTap: () => Navigator.pop(context),
              ),
              ListTile(
                leading: const Icon(Icons.notifications_outlined),
                title: const Text('Reminders'),
                subtitle: const Text(
                  'Firebase and notification setup required',
                ),
                onTap: () => Navigator.pop(context),
              ),
              ListTile(
                leading: const Icon(Icons.privacy_tip_outlined),
                title: const Text('Privacy'),
                subtitle: const Text('No wellness data is stored yet'),
                onTap: () => Navigator.pop(context),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _TodayPage extends StatefulWidget {
  const _TodayPage();

  @override
  State<_TodayPage> createState() => _TodayPageState();
}

class _TodayPageState extends State<_TodayPage> {
  int _score = 3;
  final _noteController = TextEditingController();
  final _tags = <String>{};
  final _tagOptions = const ['sleep', 'work', 'family', 'exercise', 'studies'];
  String? _message;
  bool _loading = true;
  SharedPreferencesMoodRepository? _repository;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final preferences = SharedPreferencesAsync();
    final repository = SharedPreferencesMoodRepository(preferences);
    final today = DateTime.now();
    final saved = await repository.getByDate(MoodValidator.dateId(today));
    if (!mounted) return;
    setState(() {
      _repository = repository;
      _loading = false;
      if (saved != null) {
        _score = saved.score;
        _noteController.text = saved.note ?? '';
        _tags
          ..clear()
          ..addAll(saved.tags);
      }
    });
  }

  Future<void> _save() async {
    final today = DateTime.now();
    final checkIn = MoodCheckIn(
      score: _score,
      localDate: MoodValidator.dateId(today),
      utcTimestamp: DateTime.now().toUtc(),
      timezone: 'Local',
      tags: _tags.toList(),
      note: _noteController.text.trim().isEmpty
          ? null
          : _noteController.text.trim(),
    );
    final error = MoodValidator.validate(checkIn);
    if (error != null) {
      setState(() => _message = error);
      return;
    }
    await _repository?.save(checkIn);
    if (!mounted) return;
    setState(() => _message = 'Today\'s mood check-in saved.');
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return _ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'How are you feeling today?',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: List.generate(5, (index) {
              final score = index + 1;
              return ChoiceChip(
                selected: _score == score,
                label: Text('$score'),
                onSelected: (_) => setState(() => _score = score),
              );
            }),
          ),
          const SizedBox(height: 20),
          Text('Tags', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final tag in _tagOptions)
                FilterChip(
                  label: Text(tag),
                  selected: _tags.contains(tag),
                  onSelected: (selected) {
                    setState(() {
                      if (selected) {
                        if (_tags.length < 5) _tags.add(tag);
                      } else {
                        _tags.remove(tag);
                      }
                    });
                  },
                ),
            ],
          ),
          const SizedBox(height: 20),
          TextField(
            controller: _noteController,
            maxLength: 280,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Optional private note',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: _save,
            child: const Text('Save today\'s check-in'),
          ),
          if (_message != null) ...[
            const SizedBox(height: 12),
            Text(_message!, textAlign: TextAlign.center),
          ],
        ],
      ),
    );
  }
}

class _JournalPage extends StatefulWidget {
  const _JournalPage();

  @override
  State<_JournalPage> createState() => _JournalPageState();
}

class _JournalPageState extends State<_JournalPage> {
  final _controller = TextEditingController();
  final _encryption = JournalEncryptionService();
  late final SharedPreferencesJournalRepository _repository;
  Timer? _autosave;
  List<JournalEntry> _entries = [];
  String _status = 'Ready';
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    _repository = SharedPreferencesJournalRepository(SharedPreferencesAsync());
    final entries = await _repository.getAll();
    if (!mounted) return;
    setState(() {
      _entries = entries;
      _loading = false;
    });
  }

  void _scheduleAutosave() {
    _autosave?.cancel();
    setState(() => _status = 'Unsaved');
    _autosave = Timer(const Duration(seconds: 5), _save);
  }

  Future<void> _save() async {
    if (_controller.text.trim().isEmpty) {
      setState(() => _status = 'Nothing to save');
      return;
    }
    setState(() => _status = 'Saving...');
    try {
      final encrypted = await _encryption.encrypt(_controller.text);
      final now = DateTime.now();
      final entry = JournalEntry(
        id: const Uuid().v4(),
        ciphertext: encrypted.ciphertext,
        nonce: encrypted.nonce,
        authenticationTag: encrypted.authenticationTag,
        encryptionVersion: encrypted.encryptionVersion,
        tags: const [],
        localDate: MoodValidator.dateId(now),
        createdAt: now,
        updatedAt: now,
        version: 1,
      );
      await _repository.save(entry);
      if (!mounted) return;
      setState(() {
        _entries = [entry, ..._entries];
        _controller.clear();
        _status = 'Saved';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = 'Save failed – Retry');
    }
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
  void dispose() {
    _autosave?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    return _ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Private journal',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _controller,
            maxLength: 10000,
            maxLines: 8,
            onChanged: (_) => _scheduleAutosave(),
            decoration: const InputDecoration(
              labelText: 'Write privately',
              alignLabelWithHint: true,
            ),
          ),
          const SizedBox(height: 8),
          Text(_status, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          FilledButton(onPressed: _save, child: const Text('Save entry')),
          const SizedBox(height: 24),
          if (_entries.isEmpty)
            const _StatusCard(
              icon: Icons.lock_outline_rounded,
              title: 'No entries yet',
              body: 'Saved journal entries are encrypted before local persistence.',
            )
          else
            for (final entry in _entries)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.lock_rounded),
                  title: Text(entry.localDate),
                  subtitle: Text(
                    'Encrypted entry • ${entry.updatedAt.toLocal().toString().split('.').first}',
                  ),
                  trailing: IconButton(
                    tooltip: 'Delete entry',
                    onPressed: () => _delete(entry),
                    icon: const Icon(Icons.delete_outline),
                  ),
                ),
              ),
        ],
      ),
    );
  }
}

class _InsightsPage extends StatelessWidget {
  const _InsightsPage();

  @override
  Widget build(BuildContext context) {
    return const _ResponsivePage(
      child: _StatusCard(
        icon: Icons.insights_outlined,
        title: 'No check-ins yet',
        body: 'At least seven valid mood check-ins are required before trends can be shown.',
      ),
    );
  }
}

class _ResourcesPage extends StatelessWidget {
  const _ResourcesPage();

  @override
  Widget build(BuildContext context) {
    return _ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const _StatusCard(
            icon: Icons.health_and_safety_outlined,
            title: 'Crisis support',
            body: 'If you are in immediate danger, call or text 988 in the US or contact local emergency services.',
          ),
          const SizedBox(height: 16),
          for (final resource in ResourceCatalog.entries) ...[
            Card(
              child: ListTile(
                leading: Icon(
                  resource.category == 'Crisis'
                      ? Icons.phone_outlined
                      : resource.category == 'Sleep'
                      ? Icons.nightlight_outlined
                      : Icons.air_rounded,
                ),
                title: Text(resource.title),
                subtitle: Text(resource.summary),
                trailing: const Icon(Icons.open_in_new_rounded),
                onTap: () => launchUrl(Uri.parse(resource.url)),
              ),
            ),
            const SizedBox(height: 16),
          ],
        ],
      ),
    );
  }
}

class _ResponsivePage extends StatelessWidget {
  const _ResponsivePage({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          padding: EdgeInsets.all(constraints.maxWidth >= 600 ? 32 : 20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: child,
          ),
        );
      },
    );
  }
}

class _StatusCard extends StatelessWidget {
  const _StatusCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(icon, color: scheme.onPrimaryContainer),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 8),
                  Text(body, style: Theme.of(context).textTheme.bodyLarge),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
