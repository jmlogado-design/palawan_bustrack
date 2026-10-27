========================================================================
LOGIN LOGO = THE APP ICON
round 13
========================================================================

WHAT CHANGED
------------
The login screen drew a generic Material "bus" glyph inside a blue circle. It now
shows the SAME picture your launcher icon is generated from:

    assets/images/logo.png

That is the file your pubspec.yaml already feeds to flutter_launcher_icons and
flutter_native_splash, so the app icon, the splash screen and the login screen
are finally one and the same artwork.

No new asset, no pubspec change, no new package.

HOW IT DEGRADES (so the login screen can never break)
----------------------------------------------------
If logo.png is missing or corrupt, the widget falls back to the old circle with
the embedded bus picture (the same bytes the map markers use - no file lookup),
so you still get a bus logo instead of a broken-image box.

APPLY
-----
Expand-Archive -LiteralPath "$env:LOCALAPPDATA\Temp\login_logo.zip" -DestinationPath "C:\dev\palawan_bustrack" -Force

FILES IN THIS ZIP
-----------------
lib\widgets\app_logo.dart          NEW      (the logo widget + fallback)
lib\screens\login_screen.dart     REPLACE  (uses AppLogo instead of the glyph)
README_FIRST.txt

IF THE LOGO LOOKS WRONG ON THE PHONE
------------------------------------
* Square/white box behind the picture -> logo.png has an opaque background. Use
  a transparent PNG (or tell me and I will clip it into a rounded shape).
* Nothing at all -> assets/images/logo.png is not in the project, or is not
  declared in pubspec.yaml (it is today, line 38). Copy your icon file there.
* Different file name -> open lib\widgets\app_logo.dart and change the single
  constant kAppLogoAsset at the bottom.

WHAT WAS RUN
------------
flutter analyze  ->  No issues found!
flutter test     ->  01:03 +229: All tests passed!   (226 before + 3 new)

The 3 new tests check:
  1. the login screen renders AppLogo and its image provider is
     AssetImage('assets/images/logo.png') - the launcher-icon file - and the old
     Material bus glyph is gone,
  2. the logo is 84 dp and sits above the title, which sits above the form,
  3. pointing the widget at a missing file falls back instead of throwing.

Screenshot: screenshots\login_with_app_icon.png
(the harness was given a stand-in logo.png - your project will show your own
icon file there).

Also fixed while here: the "Google button uses no image" test was changed to
only look at the Google button and at network images, because the login screen
now legitimately contains one asset image (the logo).
