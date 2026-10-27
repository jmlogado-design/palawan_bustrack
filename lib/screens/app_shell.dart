// lib/screens/app_shell.dart — NEW FILE (round 12)
//
// "hiwalay yung app header, screens and navigation bar".
//
// One place builds the frame that every portal shares:
//
//   AppHeader      <- title + profile picture (lib/widgets/app_header.dart)
//   AppTab.body    <- the screen itself
//   NavigationBar  <- the destinations
//
// Each portal (passenger / bus personnel / admin) now only says WHICH tabs it
// has; it no longer repeats Scaffold + AppBar + NavigationBar code, so the three
// portals can never drift apart again.
//
// IMPORTANT: only the selected tab is built (no IndexedStack). Two of the tabs
// host a GoogleMap platform view, and keeping every tab alive at once is exactly
// what caused "Lost connection to device" before.
import 'package:flutter/material.dart';

import '../models/user_model.dart';
import '../utils/constants.dart';
import '../widgets/app_header.dart';

class AppTab {
  const AppTab({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;
}

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.user,
    required this.title,
    required this.tabs,
    this.initialIndex = 0,
    this.photoUrl,
  });

  final AppUser user;
  final String title;
  final List<AppTab> tabs;
  final int initialIndex;

  /// Test / preview override for the header picture.
  final String? photoUrl;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  late int _index = widget.initialIndex.clamp(0, widget.tabs.length - 1);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgLight,
      // 1. header - separated from the screens
      appBar: AppHeader(
        title: widget.title,
        user: widget.user,
        photoUrl: widget.photoUrl,
      ),
      // 2. the screen itself
      body: widget.tabs[_index].builder(context),
      // 3. navigation - separated from the header
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          for (final t in widget.tabs)
            NavigationDestination(
              icon: Icon(t.icon),
              selectedIcon: Icon(t.selectedIcon),
              label: t.label,
            ),
        ],
      ),
    );
  }
}
