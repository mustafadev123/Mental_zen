import 'package:material_ui/material_ui.dart';

import '../../core/routing/app_routes.dart';
import '../insights/presentation/insights_screen.dart';
import '../journal/presentation/journal_list_screen.dart';
import '../resources/presentation/resources_screen.dart';
import '../today/presentation/today_screen.dart';
import '../reminders/presentation/reminder_device_sync.dart';

/// Bottom navigation for Today, Journal, Insights and Resources. Settings,
/// Reminders and Privacy open from the profile button. On wide or landscape
/// layouts the tabs move to a navigation rail.
class MainNavigationShell extends StatefulWidget {
  const MainNavigationShell({super.key});

  @override
  State<MainNavigationShell> createState() => _MainNavigationShellState();
}

class _Tab {
  const _Tab(this.label, this.icon, this.selectedIcon);

  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class _MainNavigationShellState extends State<MainNavigationShell> {
  int _selectedIndex = 0;

  static const _tabs = [
    _Tab('Today', Icons.wb_sunny_outlined, Icons.wb_sunny_rounded),
    _Tab('Journal', Icons.book_outlined, Icons.book_rounded),
    _Tab('Insights', Icons.insights_outlined, Icons.insights_rounded),
    _Tab('Resources', Icons.favorite_border_rounded, Icons.favorite_rounded),
  ];

  static const _screens = [
    TodayScreen(),
    JournalListScreen(),
    InsightsScreen(),
    ResourcesScreen(),
  ];

  void _select(int index) => setState(() => _selectedIndex = index);

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final useRail = size.width >= 720 || size.width > size.height * 1.2;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mental Zen'),
        actions: [
          IconButton(
            tooltip: 'Profile and settings',
            onPressed: () =>
                Navigator.of(context).pushNamed(AppRoutes.settings),
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: ReminderDeviceSync(
        child: SafeArea(
          child: Row(
            children: [
              if (useRail)
                NavigationRail(
                  selectedIndex: _selectedIndex,
                  onDestinationSelected: _select,
                  labelType: NavigationRailLabelType.all,
                  destinations: [
                    for (final tab in _tabs)
                      NavigationRailDestination(
                        icon: Icon(tab.icon),
                        selectedIcon: Icon(tab.selectedIcon),
                        label: Text(tab.label),
                      ),
                  ],
                ),
              Expanded(
                // IndexedStack keeps each tab's scroll position and state.
                child: IndexedStack(index: _selectedIndex, children: _screens),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: useRail
          ? null
          : NavigationBar(
              selectedIndex: _selectedIndex,
              onDestinationSelected: _select,
              destinations: [
                for (final tab in _tabs)
                  NavigationDestination(
                    icon: Icon(tab.icon),
                    selectedIcon: Icon(tab.selectedIcon),
                    label: tab.label,
                  ),
              ],
            ),
    );
  }
}
