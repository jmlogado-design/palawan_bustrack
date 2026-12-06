// ROUND 27 — "what i want is only the admin account are for desktop for
// monitoring and i want the google maps to be seen on desktop".
//
// The desktop build is the WEB build (Google Maps for Flutter has no Windows
// backend, but it has a web one), and on that build:
//
//   * only ADMIN may sign in — DesktopMode decides, and it is a pure function
//     so the rule can be tested without a browser or Firestore;
//   * the shell switches to a side rail at >= 900 logical px, so the console
//     looks like a console on a laptop instead of a stretched phone;
//   * a wide window never swipes (a mouse drag belongs to the map/list under
//     the pointer), and a page that hosts the map keeps the full width.
import 'package:bus_track/models/user_model.dart';
import 'package:bus_track/screens/admin/admin_home.dart';
import 'package:bus_track/screens/app_shell.dart';
import 'package:bus_track/screens/driver/driver_home.dart';
import 'package:bus_track/screens/passenger/passenger_home.dart';
import 'package:bus_track/services/trip_broadcast.dart';
import 'package:bus_track/utils/desktop_mode.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// NOTE: this file deliberately has NO dependency on the app's test fakes.
// It only needs real classes from lib/, so it runs in any project that has
// lib/ - no Firebase app, no Firestore stub, nothing to install.
AppUser _admin() => AppUser(
      uid: 'adm1',
      username: 'admin',
      displayName: 'Admin User',
      role: UserRole.admin,
      email: 'admin@example.com',
    );

Widget _pageOne(BuildContext _) =>
    Container(key: const ValueKey('page-one'), child: const Center(child: Text('PAGE one')));
Widget _pageMap(BuildContext _) =>
    Container(key: const ValueKey('page-map'), child: const Center(child: Text('PAGE map')));
Widget _pageThree(BuildContext _) =>
    Container(key: const ValueKey('page-three'), child: const Center(child: Text('PAGE three')));

Widget _shell({bool mapFillsWidth = true}) => MaterialApp(
      home: AppShell(
        user: _admin(),
        title: 'Admin Control Panel',
        tabs: [
          AppTab(
            label: 'Overview',
            icon: Icons.dashboard_outlined,
            selectedIcon: Icons.dashboard,
            builder: _pageOne,
          ),
          AppTab(
            label: 'Map',
            icon: Icons.map_outlined,
            selectedIcon: Icons.map,
            swipeAllowed: false,
            fillWidth: mapFillsWidth,
            builder: _pageMap,
          ),
          AppTab(
            label: 'Logs',
            icon: Icons.history_outlined,
            selectedIcon: Icons.history,
            builder: _pageThree,
          ),
        ],
      ),
    );

Future<void> _size(WidgetTester t, Size s) async {
  // Drive the real view: the shell reads the constraints it is given, and this
  // is what a resize of the browser window does on a laptop.
  t.view.physicalSize = s;
  t.view.devicePixelRatio = 1.0;
  addTearDown(() {
    t.view.resetPhysicalSize();
    t.view.resetDevicePixelRatio();
  });
}

void main() {
  setUp(() {
    // Never auto-resume a background trip broadcast while a shell is pumped.
    TripBroadcast.autoResumeEnabled = false;
  });

  // ---------------------------------------------------------------------
  // 1. the rule itself
  // ---------------------------------------------------------------------
  group('DesktopMode — who may sign in on the desktop build', () {
    test('admin is allowed on the desktop build', () {
      expect(
        DesktopMode.allowsRoleOn(role: UserRole.admin, desktopBuild: true),
        isTrue,
      );
    });

    test('passenger and crew are refused on the desktop build', () {
      expect(
        DesktopMode.allowsRoleOn(role: UserRole.passenger, desktopBuild: true),
        isFalse,
      );
      expect(
        DesktopMode.allowsRoleOn(role: UserRole.driver, desktopBuild: true),
        isFalse,
      );
    });

    test('the Android build is untouched — every role still signs in', () {
      for (final r in UserRole.values) {
        expect(
          DesktopMode.allowsRoleOn(role: r, desktopBuild: false),
          isTrue,
          reason: '${r.name} must still be able to use the phone app',
        );
      }
    });

    test('--dart-define=ADMIN_CONSOLE=false lifts the restriction', () {
      expect(
        DesktopMode.allowsRoleOn(
          role: UserRole.passenger,
          desktopBuild: true,
          adminOnly: false,
        ),
        isTrue,
      );
    });

    test('each refused role gets its own explanation', () {
      expect(DesktopMode.deniedMessage(UserRole.passenger),
          contains('passenger'));
      expect(DesktopMode.deniedMessage(UserRole.driver),
          contains('Bus personnel'));
      expect(DesktopMode.deniedMessage(UserRole.admin), isEmpty);
      expect(DesktopMode.noProfileMessage, contains('admin'));
    });
  });

  group('DesktopMode — layout breakpoint', () {
    test('899 px is still a phone layout, 900 px is a desktop layout', () {
      expect(DesktopMode.isWide(899), isFalse);
      expect(DesktopMode.isWide(900), isTrue);
      expect(DesktopMode.isWide(1600), isTrue);
    });
  });

  // ---------------------------------------------------------------------
  // 2. the shell on a laptop window
  // ---------------------------------------------------------------------
  group('wide window (desktop console)', () {
    testWidgets('a side rail replaces the bottom bar', (tester) async {
      await _size(tester, const Size(1400, 900));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      // every destination is reachable from the rail
      for (final label in ['Overview', 'Map', 'Logs']) {
        expect(find.text(label), findsOneWidget, reason: '$label on the rail');
      }
    });

    testWidgets('the rail switches pages', (tester) async {
      await _size(tester, const Size(1400, 900));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      expect(find.text('PAGE one'), findsOneWidget);

      await tester.tap(find.text('Logs'));
      await tester.pumpAndSettle();
      expect(find.text('PAGE three'), findsOneWidget);
      expect(
        tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
        2,
      );
    });

    testWidgets('nothing swipes on a wide window — the mouse owns the drag',
        (tester) async {
      await _size(tester, const Size(1400, 900));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      // even the plain list page refuses, because a laptop uses a mouse
      expect(
        tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>(),
      );

      await tester.fling(find.byType(PageView), const Offset(-400, 0), 1200);
      await tester.pumpAndSettle();
      expect(find.text('PAGE one'), findsOneWidget,
          reason: 'a horizontal drag must not change tab on the desktop');
    });

    testWidgets('a list page is centred at a readable width', (tester) async {
      await _size(tester, const Size(1400, 900));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      final w = tester.getSize(find.byKey(const ValueKey('page-one'))).width;
      expect(w, lessThanOrEqualTo(1180.0),
          reason: 'a table must not stretch across a 1400 px window');
      expect(w, greaterThan(600.0), reason: 'but it still uses the screen');
    });

    testWidgets('the map page keeps the full width', (tester) async {
      await _size(tester, const Size(1400, 900));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      final map = tester.getSize(find.byKey(const ValueKey('page-map')));
      final list = 1180.0;
      expect(map.width, greaterThan(list),
          reason: 'the map is the point of the console — it fills the window');
    });
  });

  // ---------------------------------------------------------------------
  // 3. the phone is unchanged
  // ---------------------------------------------------------------------
  group('narrow window (the Android app)', () {
    testWidgets('bottom bar stays, no rail', (tester) async {
      await _size(tester, const Size(412, 915));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
    });

    testWidgets('a page fills the phone width (no 1180 constraint)', (tester) async {
      await _size(tester, const Size(412, 915));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      final w = tester.getSize(find.byKey(const ValueKey('page-one'))).width;
      expect(w, closeTo(412.0, 1.0));
    });

    testWidgets('the map tab is still tap-only on the phone', (tester) async {
      await _size(tester, const Size(412, 915));
      await tester.pumpWidget(_shell());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<PageView>(find.byType(PageView)).physics,
        isA<NeverScrollableScrollPhysics>(),
      );
    });
  });

  // ---------------------------------------------------------------------
  // 4. the real portals get the desktop treatment
  //
  // These read the destination lists directly instead of pumping the portals,
  // so they never touch Firestore / Firebase. (Pumping the real AdminHome in a
  // project that has the real FirestoreService throws [core/no-app].)
  // ---------------------------------------------------------------------
  group('the real portals set the flags', () {
    test('admin: Map fills the width, the list tabs do not', () {
      final tabs = adminTabs();
      expect(tabs.firstWhere((t) => t.label == 'Map').fillWidth, isTrue);
      for (final label in ['Overview', 'Users', 'Buses', 'Logs']) {
        expect(tabs.firstWhere((t) => t.label == label).fillWidth, isFalse,
            reason: '$label is a list - it gets the readable max width');
      }
      // round 25 must stay intact
      expect(tabs.firstWhere((t) => t.label == 'Map').swipeAllowed, isFalse);
    });

    test('passenger: Live Map fills the width', () {
      final tabs = passengerTabs(_admin());
      expect(tabs.firstWhere((t) => t.label == 'Live Map').fillWidth, isTrue);
      for (final label in ['Dashboard', 'Seats', 'My Tickets', 'Settings']) {
        expect(tabs.firstWhere((t) => t.label == label).fillWidth, isFalse);
      }
    });

    test('crew: Route fills the width', () {
      final tabs = driverTabs(_admin());
      expect(tabs.firstWhere((t) => t.label == 'Route').fillWidth, isTrue);
      for (final label in ['My Bus', 'Bookings', 'Manual', 'Settings']) {
        expect(tabs.firstWhere((t) => t.label == label).fillWidth, isFalse);
      }
    });
  });

  test('fillWidth defaults to false so nothing else changes', () {
    const t = AppTab(
      label: 'x',
      icon: Icons.circle,
      selectedIcon: Icons.circle,
      builder: _pageOne,
    );
    expect(t.fillWidth, isFalse);
  });
}
