// lib/screens/app_shell.dart — NEW FILE (round 12), ROUND 21 revision
//
// "hiwalay yung app header, screens and navigation bar".
//
// One place builds the frame that every portal shares:
//
//   AppHeader      <- title + profile picture (lib/widgets/app_header.dart)
//   AppTab.body    <- the screen itself
//   NavigationBar  <- the destinations
//
// Each portal (passenger / bus personnel / admin) only says WHICH tabs it has;
// it no longer repeats Scaffold + AppBar + NavigationBar code, so the three
// portals can never drift apart again.
//
// ---------------------------------------------------------------------------
// ROUND 21 — what changed here and why
// ---------------------------------------------------------------------------
// 1. BODY BACKGROUND. ROUND 23 makes the background the dominant element: the
//    whole shell sits on `AppGradients.body`, a fully saturated blue ->
//    turquoise -> aqua sheet that never fades out, with two soft light patches
//    (`AppGradients.bodyGlow` / `bodyShade`) over it for depth. The light wash
//    that used to be the background now lives INSIDE the containers
//    (AppColors.surface). The inner Scaffold is transparent, so the sheet shows
//    behind every tab of every portal at once.
// 2. SWIPE. The tabs are a PageView: swipe right-to-left for the next tab and
//    left-to-right for the previous one. Tapping the navigation bar still works
//    and stays in sync (both drive the same PageController), so the highlighted
//    icon can never disagree with the visible page.
//
//    ROUND 25 - SWIPE OFF ON MAP TABS. A PageView swallows horizontal drags,
//    so on a tab that hosts a GoogleMap the map could not be panned or
//    pinch-zoomed: every drag moved the page instead of the map. A tab can now
//    opt out with `AppTab(swipeAllowed: false)`, and the three map tabs do
//    (passenger Live Map, crew Route, admin Map). There, dragging and pinching
//    go to the map, and you change tabs by tapping the navigation bar.
// 3. NO SHARP ENDS. The header card is rounded at the bottom (app_header.dart)
//    and the navigation bar is rounded at the top here, with a soft shadow
//    instead of a hard 1px divider.
//
// IMPORTANT: the tabs are NOT all kept alive. Each tab is built when it becomes
// visible and disposed when it goes away, which matters because two of the
// tabs host a GoogleMap platform view. Building every tab at once is exactly
// what caused "Lost connection to device" before — a PageView only ever keeps
// the page you are on plus the one you are swiping towards.
import 'package:flutter/material.dart';

import '../models/user_model.dart';
import '../utils/constants.dart';
import '../utils/desktop_mode.dart';
import '../widgets/app_header.dart';

class AppTab {
  const AppTab({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.builder,
    this.swipeAllowed = true,
    this.fillWidth = false,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final WidgetBuilder builder;

  /// ROUND 25: set to false on any tab that hosts a GoogleMap.
  ///
  /// While such a tab is selected the pager stops accepting horizontal drags,
  /// so the map gets every gesture (pan, pinch-zoom, two-finger tilt) instead
  /// of the page sliding sideways. Switching tabs there is done from the
  /// navigation bar, which still animates exactly as before.
  final bool swipeAllowed;

  /// ROUND 27: on a WIDE (desktop) window every page is centred at a readable
  /// maximum width, because a table stretched across a 1920 px monitor looks
  /// broken. A tab that hosts a full-screen map sets this to true so the map
  /// keeps the whole window instead.
  final bool fillWidth;
}

/// Set to false to go back to tap-only tabs (the shell will stop building the
/// neighbouring page while you drag).
const bool kAppShellSwipe = true;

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
  late final PageController _pager = PageController(initialPage: _index);

  @override
  void dispose() {
    _pager.dispose();
    super.dispose();
  }

  /// ROUND 25: swiping is allowed only when the flag is on in this build AND the
  /// tab currently in front of the user does not host a map.
  /// ROUND 27: a wide window never swipes. A mouse drag belongs to the widget
  /// under the pointer (the map, a list, a text field), and on a laptop the
  /// side rail is the natural way to change tabs.
  bool _swipeAllowedAt(double width) =>
      kAppShellSwipe &&
      widget.tabs[_index].swipeAllowed &&
      !DesktopMode.isWide(width);

  /// Tapping a destination: move the page, and keep the highlight in sync.
  void _goTo(int i) {
    if (i == _index) return;
    if (_pager.hasClients) {
      _pager.animateToPage(
        i,
        duration: const Duration(milliseconds: 260),
        curve: Curves.easeOutCubic,
      );
    } else {
      setState(() => _index = i);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      // 0. the shared background - dominant colour, plus two light patches
      decoration: const BoxDecoration(gradient: AppGradients.body),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // depth: an organic bright patch low-left and a shade high-right,
          // the same lighting the reference design has
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: AppGradients.bodyGlow),
            ),
          ),
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(gradient: AppGradients.bodyShade),
            ),
          ),
          _shell(context),
        ],
      ),
    );
  }

  Widget _shell(BuildContext context) {
    // ROUND 27: the layout follows the space the shell is actually given, not
    // the size of the device, so the console behaves correctly in a resized
    // browser window, in a split view, and in tests.
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = DesktopMode.isWide(constraints.maxWidth);

        final pages = PageView.builder(
          controller: _pager,
          physics: _swipeAllowedAt(constraints.maxWidth)
              ? const ClampingScrollPhysics()
              : const NeverScrollableScrollPhysics(),
          itemCount: widget.tabs.length,
          onPageChanged: (i) {
            if (i != _index) setState(() => _index = i);
          },
          itemBuilder: (context, i) {
            final tab = widget.tabs[i];
            final page = _TabPage(
              // A stable key per destination: the pager reuses elements while you
              // swipe, and without this a page could inherit the state of the one
              // that just left the screen.
              key: ValueKey<int>(i),
              builder: tab.builder,
            );
            if (!wide || tab.fillWidth) return page;
            // Desktop: keep a table or a log list at a readable width instead of
            // stretching it edge to edge.
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1180),
                child: page,
              ),
            );
          },
        );

        return Scaffold(
          // transparent so the gradient above is what you actually see
          backgroundColor: Colors.transparent,
          // 1. header - separated from the screens, rounded at the bottom
          appBar: AppHeader(
            title: widget.title,
            user: widget.user,
            photoUrl: widget.photoUrl,
          ),
          // 2. the screens. Wide window: rail + page. Phone: page only.
          body: wide
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _DesktopRail(
                      index: _index,
                      tabs: widget.tabs,
                      onSelected: _goTo,
                    ),
                    Expanded(child: pages),
                  ],
                )
              : pages,
          // 3. navigation - floating ribbon on a phone, side rail on a desktop
          bottomNavigationBar: wide ? null : _bottomBar(),
        );
      },
    );
  }

  /// Phone navigation: the floating ribbon, rounded at the top, no hard edge.
  Widget _bottomBar() {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeep.withValues(alpha: 0.12),
            blurRadius: 22,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(26)),
        child: NavigationBar(
          backgroundColor: AppColors.surface,
          selectedIndex: _index,
          onDestinationSelected: _goTo,
          destinations: [
            for (final t in widget.tabs)
              NavigationDestination(
                icon: Icon(t.icon),
                selectedIcon: Icon(t.selectedIcon),
                label: t.label,
              ),
          ],
        ),
      ),
    );
  }
}

/// ROUND 27: the desktop side rail. Same glass card language as the rest of the
/// app - translucent surface, rounded corners, soft shadow - laid out
/// vertically so the monitoring tabs are always visible on a laptop screen.
class _DesktopRail extends StatelessWidget {
  const _DesktopRail({
    required this.index,
    required this.tabs,
    required this.onSelected,
  });

  final int index;
  final List<AppTab> tabs;
  final ValueChanged<int> onSelected;

  /// Fixed width: a Row hands its non-flexible children unbounded width, and a
  /// NavigationRail needs a finite one.
  static const double width = 112;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 0, 12),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(26),
            boxShadow: [
              BoxShadow(
                color: AppColors.primaryDeep.withValues(alpha: 0.12),
                blurRadius: 22,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(26),
            child: NavigationRail(
              backgroundColor: Colors.transparent,
              selectedIndex: index,
              onDestinationSelected: onSelected,
              labelType: NavigationRailLabelType.all,
              minWidth: 86,
              groupAlignment: -1.0,
              destinations: [
                for (final t in tabs)
                  NavigationRailDestination(
                    icon: Icon(t.icon),
                    selectedIcon: Icon(t.selectedIcon),
                    label: Text(t.label),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One page of the pager. Wrapped in a lazy builder so a page that is only
/// half on screen (or off screen during a drag) is not rebuilt for nothing.
class _TabPage extends StatelessWidget {
  const _TabPage({super.key, required this.builder});

  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => builder(context);
}
