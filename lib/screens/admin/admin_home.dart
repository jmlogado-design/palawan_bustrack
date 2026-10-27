import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../app_shell.dart';
import 'buses_tab.dart';
import 'logs_tab.dart';
import 'map_monitor_tab.dart';
import 'stats_tab.dart';
import 'users_tab.dart';

/// Admin portal.
///
/// ROUND-12: frame in [AppShell]. The gear icon is gone - the account picture in
/// the header opens the Profile screen, which links to Settings and holds
/// Sign out.
class AdminHome extends StatelessWidget {
  const AdminHome({super.key, required this.user, this.photoUrl});

  final AppUser user;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      user: user,
      title: 'Admin Control Panel',
      photoUrl: photoUrl,
      tabs: const [
        AppTab(
          label: 'Overview',
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard,
          builder: _stats,
        ),
        AppTab(
          label: 'Users',
          icon: Icons.people_outline,
          selectedIcon: Icons.people,
          builder: _users,
        ),
        AppTab(
          label: 'Buses',
          icon: Icons.directions_bus_outlined,
          selectedIcon: Icons.directions_bus,
          builder: _buses,
        ),
        AppTab(
          label: 'Map',
          icon: Icons.map_outlined,
          selectedIcon: Icons.map,
          builder: _map,
        ),
        AppTab(
          label: 'Logs',
          icon: Icons.history_outlined,
          selectedIcon: Icons.history,
          builder: _logs,
        ),
      ],
    );
  }
}

Widget _stats(BuildContext context) => const StatsTab();
Widget _users(BuildContext context) => const UsersTab();
Widget _buses(BuildContext context) => const BusesTab();
Widget _map(BuildContext context) => const MapMonitorTab();
Widget _logs(BuildContext context) => const LogsTab();
