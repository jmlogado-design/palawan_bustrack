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
///
/// ROUND 27: the destinations live in [adminTabs] instead of being inlined in
/// `build`, so a test can read the tab flags without building the pages (and
/// therefore without touching Firestore). [AdminHome] only hands the list to
/// [AppShell].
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
      tabs: adminTabs(),
    );
  }
}

/// The admin destinations, in order. Public so it can be asserted in tests.
List<AppTab> adminTabs() => _adminTabs;

final List<AppTab> _adminTabs = [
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
    // ROUND 25: hosts the GoogleMap - swipe off here, the map keeps the
    // gestures (pan + pinch-zoom).
    swipeAllowed: false,
    // ROUND 27: ...and on a wide (desktop) window the map keeps the full
    // width instead of being centred at the readable 1180 px.
    fillWidth: true,
    builder: _map,
  ),
  AppTab(
    label: 'Logs',
    icon: Icons.history_outlined,
    selectedIcon: Icons.history,
    builder: _logs,
  ),
];

Widget _stats(BuildContext context) => const StatsTab();
Widget _users(BuildContext context) => const UsersTab();
Widget _buses(BuildContext context) => const BusesTab();
Widget _map(BuildContext context) => const MapMonitorTab();
Widget _logs(BuildContext context) => const LogsTab();
