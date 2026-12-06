// lib/utils/desktop_mode.dart  — NEW FILE (round 27)
//
// ONE CODEBASE, TWO BUILDS
// ---------------------------------------------------------------------------
//   flutter build apk        -> the Android app: passengers, bus personnel, admin
//   flutter build web        -> the DESKTOP console: ADMIN ONLY, opened in a
//                               browser window on a PC (or installed as an app
//                               window from the browser menu).
//
// WHY THE DESKTOP BUILD IS THE WEB BUILD
//   Google Maps for Flutter has an Android, iOS and WEB implementation, but no
//   Windows/macOS/Linux one. "Google Maps visible on a desktop" therefore means
//   the web build - the same Dart code, the same Firestore, the same map widget,
//   rendered by the Maps JavaScript API inside Chrome / Edge / Firefox on a PC.
//   Nothing in lib/ is duplicated: this file only decides WHO may sign in on
//   which build.
//
// WHAT IT ENFORCES
//   1. Admin only. A passenger or crew account that signs in on the desktop
//      build is signed straight back out and told to use the Android app.
//   2. No accidental account creation. Signing in with an account that has no
//      users/{uid} profile on the desktop build is refused BEFORE a passenger
//      profile is written - the console must never invent accounts.
//   3. A wide layout. At >= [wideBreakpoint] logical pixels the shell puts the
//      destinations in a side rail instead of a bottom bar, which is what a
//      1366x768 laptop actually needs.
//
// Turn the restriction off for a demo with:
//      flutter build web --dart-define=ADMIN_CONSOLE=false
import 'package:flutter/foundation.dart';

import '../models/user_model.dart';

class DesktopMode {
  const DesktopMode._();

  /// true  -> this build is the admin monitoring console (default).
  /// false -> this build behaves exactly like the phone app.
  /// Overridable at build time: --dart-define=ADMIN_CONSOLE=false
  static const bool adminConsole =
      bool.fromEnvironment('ADMIN_CONSOLE', defaultValue: true);

  /// Layout breakpoint, in logical pixels. 900 sits comfortably between a
  /// portrait phone (<= 500) and the smallest laptop window we care about.
  static const double wideBreakpoint = 900.0;

  /// True when the running build is the web (desktop) one.
  static bool get isDesktopBuild => kIsWeb;

  /// Pure decision function - no platform lookup, so it is unit-testable.
  static bool allowsRoleOn({
    required UserRole role,
    required bool desktopBuild,
    bool adminOnly = true,
  }) {
    if (!desktopBuild || !adminOnly) return true;
    return role == UserRole.admin;
  }

  /// The decision for THIS running build.
  static bool allowsRole(UserRole role) => allowsRoleOn(
        role: role,
        desktopBuild: isDesktopBuild,
        adminOnly: adminConsole,
      );

  static bool isWide(double width) => width >= wideBreakpoint;

  /// Shown when a passenger / crew account tries the desktop build.
  static String deniedMessage(UserRole role) => switch (role) {
        UserRole.admin => '',
        UserRole.passenger =>
          'This desktop version is for ADMIN MONITORING only. '
              'Please sign in as a passenger on the Palawan BusTrack Android app.',
        UserRole.driver =>
          'This desktop version is for ADMIN MONITORING only. '
              'Bus personnel must sign in on the Palawan BusTrack Android app.',
      };

  /// Shown when an email that has no users/{uid} document tries the desktop.
  static const String noProfileMessage =
      'No admin account found for this email. The desktop version only accepts '
      'existing admin accounts.';
}
