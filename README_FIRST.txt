ROUND 25 — map tabs no longer swipe, so pinch-zoom and pan work
===============================================================

WHAT YOU REPORTED
-----------------
"Now on the Live Map / Route / Map panel where the Google Maps is, fix it to not
apply the sliding left-to-right function because I can't zoom in or out on the
map."

WHY IT HAPPENED
---------------
The swipeable tabs are a Flutter PageView, and a PageView claims horizontal
drags. On a tab that hosts a GoogleMap, every drag moved the PAGE instead of the
map, and the pinch gesture had to fight the pager before it reached the map - so
panning and zooming felt dead.

WHAT I CHANGED
--------------
1. lib\screens\app_shell.dart
   An AppTab can now opt out: `AppTab(..., swipeAllowed: false)`.
   While a tab with that flag is in front, the pager registers NO drag
   recogniser at all (NeverScrollableScrollPhysics), so every gesture - one
   finger pan, two finger pinch-zoom, tilt - goes straight to the map.
   Tapping the navigation bar still switches tabs and still animates the page,
   so nothing else about navigation changed.

2. The three map tabs are marked:
     lib\screens\passenger\passenger_home.dart   Live Map
     lib\screens\driver\driver_home.dart         Route
     lib\screens\admin\admin_home.dart           Map
   Every other tab (Dashboard, Seats, My Tickets, Settings, My Bus, Bookings,
   Manual, Overview, Users, Buses, Logs) keeps the left/right swipe exactly as
   before.

How you move between tabs while you are on a map tab: tap the bottom navigation
bar. Swipe comes back the moment you are on any non-map tab.

FILES IN THIS ZIP
-----------------
  lib\screens\app_shell.dart                 8369
  lib\screens\passenger\passenger_home.dart  2307
  lib\screens\driver\driver_home.dart        1896
  lib\screens\admin\admin_home.dart          2023

No file is renamed or moved, no package is added, nothing is billed.

HOW TO APPLY (PowerShell 5.1)
-----------------------------
  $dl='C:\Users\ASUS TUF GAMING A15\Documents\Downloads'
  $zip=Get-ChildItem -LiteralPath $dl -Filter 'round25_map_swipe_fix.zip' | Sort-Object LastWriteTime -Descending | Select-Object -First 1
  if(-not $zip){'ZIP NOT FOUND';return}
  Expand-Archive -LiteralPath $zip.FullName -DestinationPath 'C:\dev\palawan_bustrack' -Force
  Get-ChildItem 'C:\dev\palawan_bustrack\lib\screens\app_shell.dart','C:\dev\palawan_bustrack\lib\screens\passenger\passenger_home.dart','C:\dev\palawan_bustrack\lib\screens\driver\driver_home.dart','C:\dev\palawan_bustrack\lib\screens\admin\admin_home.dart' | Select-Object FullName,Length,LastWriteTime
  Select-String -Path 'C:\dev\palawan_bustrack\lib\screens\app_shell.dart' -Pattern 'swipeAllowed'

Then:
  flutter clean; flutter pub get; flutter run --release -d R92W70H9PXH

WHAT I RAN HERE
---------------
  flutter analyze -> No issues found
  flutter test    -> 316 passed, 0 failed (7 new round-25 tests)

  The new tests prove, against the real widgets:
    * a normal tab still swipes (the fling lands on the next page);
    * on the map tab a fling of -320 px AND +320 px leaves the page where it
      is, twice, and the pager's physics really is NeverScrollableScrollPhysics;
    * the navigation bar still leaves the map tab, and after leaving, the swipe
      starts working again on the next tab and switches off again when you come
      back to the map;
    * the real passenger / crew / admin portals have swipeAllowed == false on
      their map tab and true on all their other tabs;
    * the flag defaults to true, so no existing tab changed behaviour.

CHECK ON THE PHONE
------------------
  [ ] Passenger -> Live Map: pinch with two fingers zooms, one finger drags the
      map, double tap zooms. The page must NOT slide sideways.
  [ ] Tap other tabs from the bottom bar while on Live Map - it still switches.
  [ ] Bus personnel -> Route: same (pinch + drag the map).
  [ ] Admin -> Map: same.
  [ ] Dashboard / Seats / My Tickets / Settings / My Bus / Bookings / Manual /
      Overview / Users / Buses / Logs: swipe left and right still works.

IF YOU WANT BOTH (swipe + map gestures)
---------------------------------------
That is not possible on one surface - a gesture is either the page's or the
map's. If you would rather keep swiping on the map tab and give up dragging the
map by finger (zoom buttons only), say so and I will flip the flag back and add
+/- zoom buttons to the map instead.
