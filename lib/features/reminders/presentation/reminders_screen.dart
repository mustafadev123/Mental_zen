import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/responsive_page.dart';
import '../../../domain/models/reminder_settings.dart';
import '../../../domain/repositories/save_outcome.dart';
import '../../../domain/services/push_notifications.dart';
import '../../../domain/services/reminder_policy.dart';
import '../application/reminder_providers.dart';

/// Screen 7: Reminders. Goal, times, days, quiet hours, a daily cap and the
/// delivery log. Off by default; if notifications are blocked a banner
/// explains how to allow them and the rest of the app works as usual.
class RemindersScreen extends ConsumerStatefulWidget {
  const RemindersScreen({super.key});

  @override
  ConsumerState<RemindersScreen> createState() => _RemindersScreenState();
}

class _RemindersScreenState extends ConsumerState<RemindersScreen> {
  static const _weekdays = [
    (1, 'M', 'Monday'),
    (2, 'T', 'Tuesday'),
    (3, 'W', 'Wednesday'),
    (4, 'T', 'Thursday'),
    (5, 'F', 'Friday'),
    (6, 'S', 'Saturday'),
    (7, 'S', 'Sunday'),
  ];

  /// Unsaved edits; null means "same as stored".
  ReminderSettings? _draft;
  List<String> _errors = const [];
  bool _saving = false;

  void _toast(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  void _edit(ReminderSettings Function(ReminderSettings) change) {
    final stored = _stored;
    setState(() {
      _draft = change(_draft ?? stored);
      _errors = const [];
    });
  }

  ReminderSettings get _stored =>
      ref.read(reminderSettingsProvider).value ??
      ReminderSettings.defaults(timezone: '');

  Future<void> _save(ReminderSettings settings, {String? success}) async {
    if (settings.enabled) {
      final errors = ReminderPolicy.validate(settings);
      if (errors.isNotEmpty) {
        setState(() => _errors = errors);
        return;
      }
    }
    setState(() {
      _saving = true;
      _errors = const [];
    });
    try {
      final result = await saveReminderSettings(ref, settings);
      if (!mounted) return;
      setState(() => _draft = null);
      final message = success ?? 'Reminders updated.';
      _toast(
        result.outcome == SaveOutcome.synced
            ? message
            : '$message Saved offline · will sync',
      );
    } catch (_) {
      if (mounted) _toast('Couldn\'t save reminders. Try again.');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _resume(ReminderSettings settings) async {
    try {
      await ref.read(reminderRepositoryProvider).resume(settings);
      if (mounted) _toast('Reminders resumed.');
    } catch (_) {
      if (mounted) _toast('Couldn\'t resume reminders. Try again.');
    }
  }

  Future<ClockTime?> _pickTime(ClockTime initial, String help) async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: initial.hour, minute: initial.minute),
      helpText: help,
    );
    return picked == null ? null : ClockTime(picked.hour, picked.minute);
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(reminderSettingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Reminders')),
      body: switch (settings) {
        AsyncValue(hasError: true, value: null) => const ResponsivePage(
          child: _Notice(
            icon: Icons.cloud_off_rounded,
            text: 'Couldn\'t load reminder settings. Check your connection.',
          ),
        ),
        AsyncValue(isLoading: true, value: null) => const Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(),
              SizedBox(height: 12),
              Text('Loading settings…'),
            ],
          ),
        ),
        AsyncValue(:final value) => _buildBody(
          value ?? ReminderSettings.defaults(timezone: ''),
        ),
      },
    );
  }

  Widget _buildBody(ReminderSettings stored) {
    final textTheme = Theme.of(context).textTheme;
    final draft = _draft ?? stored;
    final dirty = _draft != null;
    final log = ref.watch(reminderLogProvider).value ?? const [];
    final permission = ref.watch(notificationPermissionProvider).value;
    final paused =
        stored.enabled && ReminderPolicy.isPaused(log, stored.resumedAt);

    return ResponsivePage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (stored.enabled && permission == NotificationPermission.denied)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _Banner(
                icon: Icons.notifications_off_outlined,
                text:
                    'Notifications are blocked for Mental Zen, so reminders '
                    'can\'t reach you. Everything else works as usual.',
                action: 'Open settings',
                onPressed: () =>
                    ref.read(pushNotificationsProvider).openSettings(),
              ),
            ),
          if (paused)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _Banner(
                icon: Icons.pause_circle_outline_rounded,
                text:
                    'Reminders are paused because '
                    '${ReminderPolicy.pauseAfterIgnored} in a row went '
                    'unanswered. They stay off until you resume.',
                action: 'Resume',
                onPressed: () => _resume(stored),
              ),
            ),
          Card(
            margin: EdgeInsets.zero,
            child: SwitchListTile(
              title: const Text('Reminders'),
              subtitle: const Text(
                'At most 2 a day, never during quiet hours.',
              ),
              value: draft.enabled,
              onChanged: _saving
                  ? null
                  : (on) => _save(
                      draft.copyWith(enabled: on),
                      success: on ? 'Reminders on.' : 'Reminders off.',
                    ),
            ),
          ),
          const SizedBox(height: 20),
          _Section(
            title: 'Goal',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final goal in ReminderGoal.values)
                  ChoiceChip(
                    label: Text(goal.label),
                    selected: draft.goal == goal,
                    onSelected: (_) => _edit((s) => s.copyWith(goal: goal)),
                  ),
              ],
            ),
          ),
          _Section(
            title: 'Times',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final time in draft.times)
                  InputChip(
                    avatar: const Icon(Icons.schedule_rounded, size: 18),
                    label: Text(time.label),
                    tooltip: 'Change ${time.label}',
                    onPressed: () async {
                      final picked = await _pickTime(time, 'Reminder time');
                      if (picked == null) return;
                      _edit(
                        (s) => s.copyWith(
                          times: [
                            for (final t in s.times) t == time ? picked : t,
                          ],
                        ),
                      );
                    },
                    onDeleted: draft.times.length > 1
                        ? () => _edit(
                            (s) =>
                                s.copyWith(times: [...s.times]..remove(time)),
                          )
                        : null,
                    deleteButtonTooltipMessage: 'Remove ${time.label}',
                  ),
                if (draft.times.length < ReminderPolicy.maxTimes)
                  ActionChip(
                    avatar: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Add time'),
                    onPressed: () async {
                      final picked = await _pickTime(
                        const ClockTime(9, 0),
                        'Second reminder time',
                      );
                      if (picked == null) return;
                      _edit((s) => s.copyWith(times: [...s.times, picked]));
                    },
                  ),
              ],
            ),
          ),
          _Section(
            title: 'Days',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final (day, short, name) in _weekdays)
                      Semantics(
                        label: name,
                        excludeSemantics: true,
                        selected: draft.days.contains(day),
                        button: true,
                        child: FilterChip(
                          showCheckmark: false,
                          label: Text(short),
                          selected: draft.days.contains(day),
                          onSelected: (on) => _edit(
                            (s) => s.copyWith(
                              days: on
                                  ? {...s.days, day}
                                  : ({...s.days}..remove(day)),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () =>
                          _edit((s) => s.copyWith(days: {1, 2, 3, 4, 5, 6, 7})),
                      child: const Text('Every day'),
                    ),
                    TextButton(
                      onPressed: () =>
                          _edit((s) => s.copyWith(days: {1, 2, 3, 4, 5})),
                      child: const Text('Weekdays'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          _Section(
            title: 'Quiet hours',
            child: Card(
              margin: EdgeInsets.zero,
              child: Column(
                children: [
                  ListTile(
                    leading: const Icon(Icons.bedtime_outlined),
                    title: const Text('Start'),
                    trailing: Text(draft.quietStart.label),
                    onTap: () async {
                      final picked = await _pickTime(
                        draft.quietStart,
                        'Quiet hours start',
                      );
                      if (picked != null) {
                        _edit((s) => s.copyWith(quietStart: picked));
                      }
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.wb_twilight_rounded),
                    title: const Text('End'),
                    trailing: Text(draft.quietEnd.label),
                    onTap: () async {
                      final picked = await _pickTime(
                        draft.quietEnd,
                        'Quiet hours end',
                      );
                      if (picked != null) {
                        _edit((s) => s.copyWith(quietEnd: picked));
                      }
                    },
                  ),
                ],
              ),
            ),
          ),
          _Section(
            title: 'Daily limit',
            child: Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 1, label: Text('1 a day')),
                  ButtonSegment(value: 2, label: Text('2 a day')),
                ],
                selected: {draft.dailyCap},
                onSelectionChanged: (value) =>
                    _edit((s) => s.copyWith(dailyCap: value.first)),
              ),
            ),
          ),
          for (final error in _errors)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                error,
                style: textTheme.bodyMedium?.copyWith(color: AppTheme.error),
              ),
            ),
          const SizedBox(height: 4),
          FilledButton(
            onPressed: dirty && !_saving ? () => _save(draft) : null,
            child: Text(_saving ? 'Saving…' : 'Save changes'),
          ),
          const SizedBox(height: 32),
          Semantics(
            header: true,
            child: Text('Why did I get this?', style: textTheme.titleMedium),
          ),
          const SizedBox(height: 4),
          Text(
            'Every reminder, sent or held back, with the reason.',
            style: textTheme.bodySmall?.copyWith(color: AppTheme.secondaryText),
          ),
          const SizedBox(height: 8),
          if (log.isEmpty)
            const _Notice(
              icon: Icons.history_rounded,
              text: 'Nothing yet. Reminders will appear here once they start.',
            )
          else
            for (final event in log) _LogTile(event: event),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleSmall),
          ),
          const SizedBox(height: 8),
          child,
        ],
      ),
    );
  }
}

class _Banner extends StatelessWidget {
  const _Banner({
    required this.icon,
    required this.text,
    required this.action,
    required this.onPressed,
  });

  final IconData icon;
  final String text;
  final String action;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      color: AppTheme.surfaceHigh,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, color: AppTheme.warning),
                const SizedBox(width: 12),
                Expanded(child: Text(text)),
              ],
            ),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onPressed, child: Text(action)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Row(
        children: [
          Icon(icon, color: AppTheme.secondaryText),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: Theme.of(context).textTheme.bodyMedium
                  ?.copyWith(color: AppTheme.secondaryText),
            ),
          ),
        ],
      ),
    );
  }
}

class _LogTile extends StatelessWidget {
  const _LogTile({required this.event});

  final ReminderEvent event;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    final sent = event.action == ReminderAction.sent;
    final date = DateTime.tryParse(event.localDate);
    final when = [
      if (date != null) DateFormat('EEE, MMM d').format(date),
      event.time.label,
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            sent
                ? Icons.notifications_active_outlined
                : Icons.notifications_paused_outlined,
            color: sent ? AppTheme.mint : AppTheme.secondaryText,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${sent ? 'Sent' : 'Not sent'} · $when',
                  style: textTheme.titleSmall,
                ),
                const SizedBox(height: 2),
                Text(
                  ReminderPolicy.explain(event),
                  style: textTheme.bodyMedium,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
