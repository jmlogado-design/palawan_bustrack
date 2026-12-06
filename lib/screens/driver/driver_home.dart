import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../app_shell.dart';
import '../settings/settings_tab.dart';
import 'bookings_tab.dart';
import 'driver_route_tab.dart';
import 'manual_entry_tab.dart';
import 'my_bus_tab.dart';

/// Bus personnel portal.
///
/// ROUND-12: frame in [AppShell] (header / screen / navigation bar), header
/// shows the account picture only, and Sign out lives on the Profile screen.
class DriverHome extends StatelessWidget {
  const DriverHome({super.key, required this.user, this.photoUrl});

  final AppUser user;
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      user: user,
      title: 'Bus Personnel Portal',
      photoUrl: photoUrl,
      tabs: driverTabs(user),
    );
  }
}

/// ROUND 27: the destinations as a plain function so tests can read the tab
/// flags without building the pages (no Firestore, no Firebase).
List<AppTab> driverTabs(AppUser user) => [
        AppTab(
          label: 'My Bus',
          icon: Icons.directions_bus_outlined,
          selectedIcon: Icons.directions_bus,
          builder: (_) => MyBusTab(user: user),
        ),
        AppTab(
          label: 'Bookings',
          icon: Icons.receipt_long_outlined,
          selectedIcon: Icons.receipt_long,
          builder: (_) => BookingsTab(user: user),
        ),
        AppTab(
          label: 'Manual',
          icon: Icons.edit_outlined,
          selectedIcon: Icons.edit,
          builder: (_) => ManualEntryTab(user: user),
        ),
        AppTab(
          label: 'Route',
          icon: Icons.route_outlined,
          selectedIcon: Icons.route,
          // ROUND 25: hosts the GoogleMap - swipe off here, the map keeps the
          // gestures (pan + pinch-zoom).
          swipeAllowed: false,
          fillWidth: true,
          builder: (_) => DriverRouteTab(user: user),
        ),
        AppTab(
          label: 'Settings',
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings,
          builder: (_) => SettingsTab(user: user),
        ),
];
