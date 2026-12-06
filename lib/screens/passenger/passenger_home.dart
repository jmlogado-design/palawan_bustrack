import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../app_shell.dart';
import '../settings/settings_tab.dart';
import 'dashboard_tab.dart';
import 'my_tickets_tab.dart';
import 'routes_tab.dart';
import 'tracker_tab.dart';

/// Passenger portal.
///
/// ROUND-12: the frame (header / screen / navigation bar) lives in [AppShell];
/// this file only lists the destinations. The header shows the account picture
/// instead of the name and has no logout icon - both moved to the Profile
/// screen, which opens when the picture is tapped.
class PassengerHome extends StatelessWidget {
  const PassengerHome({super.key, required this.user, this.photoUrl});

  final AppUser user;

  /// Test / preview override for the header picture.
  final String? photoUrl;

  @override
  Widget build(BuildContext context) {
    return AppShell(
      user: user,
      title: 'Passenger Portal',
      photoUrl: photoUrl,
      tabs: passengerTabs(user),
    );
  }
}

/// ROUND 27: the destinations as a plain function so tests can read the tab
/// flags without building the pages (no Firestore, no Firebase).
List<AppTab> passengerTabs(AppUser user) => [
        AppTab(
          label: 'Dashboard',
          icon: Icons.dashboard_outlined,
          selectedIcon: Icons.dashboard,
          builder: (_) => DashboardTab(user: user),
        ),
        AppTab(
          label: 'Live Map',
          icon: Icons.map_outlined,
          selectedIcon: Icons.map,
          // ROUND 25: this tab hosts the GoogleMap, so it opts out of the
          // left/right swipe - otherwise every drag panned the page instead of
          // the map and pinch-zoom never reached the map.
          swipeAllowed: false,
          fillWidth: true,
          builder: (_) => const TrackerTab(),
        ),
        AppTab(
          // was "Available Seat" - shortened so the label fits on one line and
          // matches the wording used everywhere else in the app.
          label: 'Seats',
          icon: Icons.event_seat_outlined,
          selectedIcon: Icons.event_seat,
          builder: (_) => const RoutesTab(),
        ),
        AppTab(
          label: 'My Tickets',
          icon: Icons.receipt_long_outlined,
          selectedIcon: Icons.receipt_long,
          builder: (_) => MyTicketsTab(user: user),
        ),
        AppTab(
          label: 'Settings',
          icon: Icons.settings_outlined,
          selectedIcon: Icons.settings,
          builder: (_) => SettingsTab(user: user),
        ),
];
