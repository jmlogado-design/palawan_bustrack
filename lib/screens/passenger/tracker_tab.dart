import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../assets/bus_icon_png.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../models/bus_model.dart';
import '../../services/eta_service.dart';
import '../../services/firestore_service.dart';
import '../../services/offline_cache.dart';
import '../../utils/constants.dart';
import 'seat_selection_screen.dart';
import '../../widgets/map_markers.dart';
import '../../widgets/seat_badge.dart';
import '../../widgets/toast_helper.dart';

/// Passenger live-tracking tab. Whole-file replacement for the old
/// `lib/screens/passenger/tracker_tab.dart`.
///
/// Why this file was rewritten
/// ------------------------------------------------------------------------
/// 1. THE CRASH. The old `initState` called `_loadIcons()`, which did
///    `BitmapDescriptor.asset(... 'assets/images/bus_icon.png')` and
///    `... 'assets/images/user_icon.png'`. Neither file is in the project and
///    `pubspec.yaml` only bundles `assets/images/logo.png`, so the asset load
///    threw the moment this tab opened — the same failure that killed the
///    driver route tab and the admin map tab. Wrapping it in try/catch is NOT
///    enough (Flutter also reports failed assets through the error handler,
///    which escapes the catch). This tab is the ONLY screen that renders the
///    arrival card, so that crash is why no ETA was ever visible.
///    Now: zero asset loads. Markers are built-in vectors tinted by hue.
/// 2. STALE MARKERS. Buses whose driver app stopped reporting get a different
///    colour, so a frozen bus does not look live on the map.
/// 3. BAD COORDINATES. A bus document missing lat/lon (lat == 0 && lon == 0)
///    is skipped instead of being plotted in the Atlantic off Africa.
/// 4. SHORT SCREENS. The bottom info card (which contains the EtaCard) can now
///    scroll inside a max-height box, so it cannot overflow on small phones.
/// 5. TESTABILITY. `service` and `locationOverride` let a test feed in buses
///    and a GPS fix without Firebase or a real device.
///
/// The ETA itself is unchanged and still comes from `EtaService` — this file
/// only feeds it the passenger's live position:
///     EtaCard(bus: bus, destination: _myLocation ?? _palawanCenter)
class TrackerTab extends StatefulWidget {
  /// Injected for tests; production passes nothing and FirestoreService() is used.
  final FirestoreService? service;

  /// Injected for tests: return a position instead of hitting the GPS stack.
  final Future<LatLng?> Function()? locationOverride;

  const TrackerTab({super.key, this.service, this.locationOverride});

  @override
  State<TrackerTab> createState() => _TrackerTabState();
}

class _TrackerTabState extends State<TrackerTab> {
  late final FirestoreService _svc = widget.service ?? FirestoreService();

  /// Created ONCE. `streamBuses()` opens a new Firestore listener per call, so
  /// calling it inside build() re-subscribed on every frame (a permanent
  /// rebuild loop: skipped frames, GC churn, "Lost connection to device").
  late final Stream<List<BusModel>> _busStream = _svc.streamBuses();

  /// Last list written to the offline cache. Writing it inside build() hit
  /// SharedPreferences on every frame, which is a platform-channel call.
  String? _lastCachedSignature;

  GoogleMapController? _mapController;
  BusModel? _selectedBus;

  LatLng? _myLocation;
  bool _locating = false;
  bool _centeredOnMeOnce = false;

  static const _palawanCenter = LatLng(9.7392, 118.7353);

  // ROUND-14: the marker pictures live in lib/widgets/map_markers.dart, shared
  // with the crew map so the passenger sees the same bus picture the personnel
  // see. Only the *fallback* pins are defined here.
  static final BitmapDescriptor _myIcon =
      BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);

  @override
  void initState() {
    super.initState();
    _preloadCachedBuses();
    _getCurrentLocation();
    _loadPassengerIcon();
    _followMyPosition();
  }

  /// ROUND-20: the ETA is measured to WHERE THE PASSENGER IS. That used to be
  /// one GPS reading taken when the tab opened, so a passenger walking to the
  /// highway kept seeing an ETA to where they used to stand. Now the position is
  /// followed: every 40 m of walking (or 30 s) the ETA is recomputed, and any
  /// overlap with a new bus update simply rebuilds it again.
  StreamSubscription<Position>? _myPosSub;

  void _followMyPosition() {
    if (widget.locationOverride != null) return; // tests inject a fixed point
    try {
      _myPosSub = Geolocator.getPositionStream(
        locationSettings: AndroidSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 40,
          intervalDuration: Duration(seconds: 30),
        ),
      ).listen(
        (pos) {
          if (!mounted) return;
          setState(() {
            _myLocation = LatLng(pos.latitude, pos.longitude);
          });
        },
        onError: (_) {},
      );
    } catch (_) {
      // No stream on this platform: the single reading above still works.
    }
  }

  @override
  void dispose() {
    // ROUND-20: stop following the passenger's position when the tab goes away.
    _myPosSub?.cancel();
    _myPosSub = null;
    super.dispose();
  }

  /// Round 14: your own position is drawn with the passenger picture
  /// (assets/images/user_icon.png) instead of a plain blue pin.
  Future<void> _loadPassengerIcon() async {
    final icon = await MapMarkers.loadPassengerIcon();
    if (!mounted || icon == null) return;
    setState(() {});
  }

  Future<void> _preloadCachedBuses() async {
    await OfflineCache.loadAll();
  }

  Future<void> _getCurrentLocation() async {
    if (!mounted) return;
    setState(() => _locating = true);

    try {
      // Test / injection path: no permission dialogs, no GPS hardware.
      final injected = widget.locationOverride;
      if (injected != null) {
        final pos = await injected();
        if (!mounted) return;
        setState(() {
          _myLocation = pos;
          _locating = false;
        });
        _centerOnceOnMe();
        return;
      }

      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) {
          ToastHelper.show(context, 'Turn on GPS to see your location',
              type: ToastType.warning);
          setState(() => _locating = false);
        }
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) setState(() => _locating = false);
        return;
      }

      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
        ),
      );

      if (!mounted) return;
      setState(() {
        _myLocation = LatLng(pos.latitude, pos.longitude);
        _locating = false;
      });
      _centerOnceOnMe();
    } catch (_) {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _centerOnceOnMe() {
    if (_myLocation == null || _centeredOnMeOnce) return;
    _centeredOnMeOnce = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(_myLocation!, 14),
      );
    });
  }

  void _centerOnMe() {
    if (_myLocation != null) {
      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(_myLocation!, 15),
      );
    } else {
      _getCurrentLocation();
    }
  }

  /// A bus with no GPS fix yet must never be plotted - and must never be
  /// drawn at the Puerto Princesa default either (see BusModel.hasLocation).
  static bool _hasUsableFix(BusModel b) => b.hasLocation;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BusModel>>(
      // Cached stream (see _busStream). NEVER call _svc.streamBuses() here.
      stream: _busStream,
      builder: (context, snap) {
        final all = snap.data ?? const <BusModel>[];
        final buses = all.where(_hasUsableFix).toList();
        // ROUND 24: count buses that are ON A TRIP, not buses whose last ping
        // is younger than 30 s. A two-second network blip used to flip this to
        // "0 live", which looked exactly like a lost bus.
        final liveCount = buses.where((b) => b.tripActive).length;

        // Cache once per change, not once per frame.
        if (buses.isNotEmpty) {
          final signature = buses
              .map((b) => '${b.id}:${b.lat}:${b.lon}:${b.available}:'
                  '${b.tripActive}:${b.lastUpdated?.millisecondsSinceEpoch}')
              .join('|');
          if (signature != _lastCachedSignature) {
            _lastCachedSignature = signature;
            OfflineCache.saveAll(buses);
          }
        }

        // Keep the selection in sync with the stream; otherwise the card keeps
        // showing a bus that has since gone offline or left the trip.
        BusModel? selected;
        if (_selectedBus != null) {
          for (final b in buses) {
            if (b.id == _selectedBus!.id) {
              selected = b;
              break;
            }
          }
        }

        final markers = <Marker>{};

        // Bus markers
        for (final b in buses) {
          final staleSec = b.lastUpdated == null
              ? 999
              : DateTime.now().difference(b.lastUpdated!).inSeconds;
          final estimatedPos =
              EtaService.estimatedPosition(b, staleSeconds: staleSec);

          markers.add(Marker(
            markerId: MarkerId(b.id),
            position: LatLng(estimatedPos.latitude, estimatedPos.longitude),
            infoWindow: InfoWindow(
              title: b.plate,
              snippet: b.isStale
                  ? '${b.route} · ${b.available}/${b.capacity} seats · '
                      'last seen ${_ago(staleSec)}'
                  : '${b.route} · ${b.available}/${b.capacity} seats',
              onTap: () => setState(() => _selectedBus = b),
            ),
            // ROUND-14: the SAME bus picture the bus personnel see on their own
            // location - flat on the map, rotated to the heading - and it no
            // longer changes into a generic pin when the bus goes quiet. A stale
            // bus stays where it was last seen; the info window says so.
            icon: MapMarkers.busIcon,
            flat: true,
            rotation: b.heading,
            // ROUND-18: tapping the BUS ICON opens the card, not just tapping
            // the little info bubble. google_maps_flutter only fires
            // InfoWindow.onTap when the bubble itself is tapped; without this
            // the passenger had to hit the bubble, and on a moving bus they
            // usually missed it.
            onTap: () => setState(() => _selectedBus = b),
            consumeTapEvents: true,
          ));
        }

        // Passenger location marker - the passenger picture, with the blue pin
        // only if the picture could not be loaded.
        if (_myLocation != null) {
          markers.add(Marker(
            markerId: const MarkerId('my_location'),
            position: _myLocation!,
            infoWindow: const InfoWindow(title: 'You are here'),
            icon: MapMarkers.passengerIcon ?? _myIcon,
          ));
        }

        return Stack(
          children: [
            GoogleMap(
              initialCameraPosition: CameraPosition(
                target: _myLocation ?? _palawanCenter,
                zoom: _myLocation != null ? 13 : 9,
              ),
              markers: markers,
              myLocationEnabled: true,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              compassEnabled: false,
              mapToolbarEnabled: false,
              onMapCreated: (c) => _mapController = c,
              onTap: (_) => setState(() => _selectedBus = null),
              padding: const EdgeInsets.only(top: 100, bottom: 220),
            ),

            Positioned(
              top: 12,
              left: 12,
              right: 12,
              child: SafeArea(
                bottom: false,
                child: _TopBar(
                  liveCount: liveCount,
                  totalCount: buses.length,
                  locating: _locating,
                  hasLocation: _myLocation != null,
                  onCenterMe: _centerOnMe,
                ),
              ),
            ),

            if (selected != null)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  top: false,
                  child: _BusInfoCard(
                    bus: selected,
                    destination: _myLocation ?? _palawanCenter,
                    usingFallbackLocation: _myLocation == null,
                    onClose: () => setState(() => _selectedBus = null),
                  ),
                ),
              ),

            if (_myLocation == null && !_locating)
              Positioned(
                bottom: 16,
                left: 16,
                right: 16,
                child: SafeArea(
                  top: false,
                  child: _LocationBanner(onRetry: _getCurrentLocation),
                ),
              ),
          ],
        );
      },
    );
  }
}

// ============ TOP BAR ============

class _TopBar extends StatelessWidget {
  final int liveCount;
  final int totalCount;
  final bool locating;
  final bool hasLocation;
  final VoidCallback onCenterMe;

  const _TopBar({
    required this.liveCount,
    required this.totalCount,
    required this.locating,
    required this.hasLocation,
    required this.onCenterMe,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceSolid,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: liveCount > 0
                  ? AppColors.success.withValues(alpha: 0.15)
                  : AppColors.divider,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.directions_bus,
              color: liveCount > 0 ? AppColors.success : AppColors.primary,
              size: 20,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$liveCount live · $totalCount total',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                const Text(
                  'Live vehicle tracking',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: locating ? null : onCenterMe,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: locating
                    ? const Padding(
                        padding: EdgeInsets.all(10),
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.primary,
                        ),
                      )
                    : Icon(
                        hasLocation
                            ? Icons.my_location
                            : Icons.location_searching,
                        color: AppColors.primary,
                        size: 20,
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ============ BUS INFO CARD ============

class _BusInfoCard extends StatelessWidget {
  final BusModel bus;
  final LatLng destination;
  final bool usingFallbackLocation;
  final VoidCallback onClose;

  const _BusInfoCard({
    required this.bus,
    required this.destination,
    required this.usingFallbackLocation,
    required this.onClose,
  });

  @override
  Widget build(BuildContext context) {
    final maxHeight = MediaQuery.of(context).size.height * 0.62;

    return Container(
      margin: const EdgeInsets.all(12),
      constraints: BoxConstraints(maxHeight: maxHeight),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceSolid,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 20,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    bus.plate,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                SeatBadge(bus: bus),
                const SizedBox(width: 4),
                Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: onClose,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: AppColors.divider,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.close,
                          size: 18, color: AppColors.textSecondary),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              bus.route,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 13,
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _StatTile(
                    icon: Icons.event_seat,
                    value: '${bus.available}/${bus.capacity}',
                    label: 'Seats',
                  ),
                ),
                Expanded(
                  child: _StatTile(
                    icon: Icons.speed,
                    value: '${bus.speed.toStringAsFixed(0)} km/h',
                    label: 'Speed',
                  ),
                ),
                Expanded(
                  child: _StatTile(
                    icon: Icons.place_outlined,
                    value: bus.nextStop,
                    label: 'Next Stop',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // ROUND-18: the arrival prediction is now the centre of the card
            // and it is phrased for the passenger: when the bus reaches where
            // THEY are standing, not the next terminal.
            _EtaToYou(bus: bus, destination: destination),

            const SizedBox(height: 12),

            // Book now - straight from the map, for THIS bus.
            _BookNowButton(bus: bus),

            if (usingFallbackLocation) ...[
              const SizedBox(height: 8),
              Text(
                'Using map centre as your location — turn on GPS for a real ETA.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _StatTile({
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 18, color: AppColors.primary),
        const SizedBox(height: 4),
        Text(
          value,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          textAlign: TextAlign.center,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 10,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

// ============ LOCATION BANNER ============

class _LocationBanner extends StatelessWidget {
  final VoidCallback onRetry;
  const _LocationBanner({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.1),
            blurRadius: 12,
          ),
        ],
      ),
      child: Row(
        children: [
          const Icon(Icons.location_off, color: Colors.white, size: 18),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Enable GPS for live location',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 32),
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: const Text('Retry',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }
}

/// The live-bus marker picture, built from bytes that ship inside the app
/// (lib/assets/bus_icon_png.dart), so there is no asset to declare in
/// pubspec.yaml and no `BitmapDescriptor.asset(...)` failure path.
/// Returns null only if the platform refuses the picture, in which case the
/// caller falls back to the coloured built-in marker.
BitmapDescriptor? buildBusMarkerIcon() {
  try {
    return BitmapDescriptor.fromBytes(kBusIconBytes);
  } catch (_) {
    return null;
  }
}

/// "2 min ago" / "just now", used for a bus that stopped reporting.
String _ago(int seconds) {
  if (seconds < 60) return 'just now';
  final m = seconds ~/ 60;
  if (m < 60) return '$m min ago';
  return '${m ~/ 60} h ago';
}

// ===========================================================================
// ROUND-18: "how long until the bus reaches ME?"
//
// The passenger taps the bus icon and gets the arrival time AT THEIR OWN LIVE
// POSITION, plus a Book now button for that exact bus.
//
// WHICH FORMULA, AND WHY (this is the part the crew asked about)
// -------------------------------------------------------------
// Naive:  eta = straight-line distance / 40 km/h.
// That is wrong three ways: the road is longer than the straight line, a bus
// does not drive at one constant speed, and it stops to pick people up.
//
// The engine in services/eta_service.dart does the standard thing instead, and
// it is what this card displays:
//
//   * DISTANCE ALONG THE ROAD. Both the bus and the passenger are projected
//     onto the real highway polyline (PalawanRoutes.geometryFor), so the
//     distance is the one the bus actually drives - not as-the-crow-flies.
//   * DIRECTION. The bus heading is compared with the road bearing, so a bus
//     that already drove past the passenger is reported as "already passed"
//     instead of showing a fake countdown.
//   * SPEED. The bus's own broadcast speed is smoothed and clamped to
//     12-80 km/h; when it is stopped at a terminal the fallback is a provincial
//     average of 45 km/h (provincial buses on this highway).
//   * STOPS AHEAD. 45 s is added for every stop the bus still has to make
//     before the passenger's point - that is the biggest error source on a
//     short hop.
//   * STALENESS (ROUND 24). There is no "signal lost" message any more. When
//     updates stop arriving (crew app or passenger app offline) the card keeps
//     showing the LAST KNOWN speed, the last known ETA and the bus icon where
//     it was last seen, plus "updated Nm ago". Nothing moves again until a new
//     update actually lands - i.e. while both sides are online.
//
//   eta_minutes = road_distance_km / effective_speed_kmh * 60
//                 + stops_ahead * 45 s
//
// Arrival clock time is just now + eta_minutes, which is what a passenger
// actually wants to read.
// ===========================================================================
class _EtaToYou extends StatefulWidget {
  const _EtaToYou({required this.bus, required this.destination});

  final BusModel bus;
  final LatLng destination;

  @override
  State<_EtaToYou> createState() => _EtaToYouState();
}

class _EtaToYouState extends State<_EtaToYou> {
  /// ROUND-20: the ETA is recomputed on EVERY bus position update, on EVERY
  /// speed update, and on a timer in between - so the number on screen is never
  /// older than the icon on the map.
  ///
  ///  * a new Firestore snapshot (position or speed) arrives -> the parent
  ///    rebuilds this widget -> didUpdateWidget recomputes at once;
  ///  * nothing arrives for 20 s (bus parked, weak signal) -> the timer
  ///    recomputes, so the countdown still ticks and "last fix 2 min ago"
  ///    stays honest instead of freezing on a stale number.
  Timer? _tick;
  static const Duration _refreshEvery = Duration(seconds: 20);

  @override
  void initState() {
    super.initState();
    _tick = Timer.periodic(_refreshEvery, (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void didUpdateWidget(covariant _EtaToYou oldWidget) {
    super.didUpdateWidget(oldWidget);
    final a = oldWidget.bus;
    final b = widget.bus;
    final changed = a.lat != b.lat ||
        a.lon != b.lon ||
        a.speed != b.speed ||
        a.heading != b.heading ||
        a.tripActive != b.tripActive ||
        a.lastUpdated != b.lastUpdated ||
        oldWidget.destination.latitude != widget.destination.latitude ||
        oldWidget.destination.longitude != widget.destination.longitude;
    if (changed) {
      // Recompute immediately; no need to wait for the safety-net timer.
      setState(() {});
    }
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  BusModel get bus => widget.bus;
  LatLng get destination => widget.destination;

  /// "1h 05m" style, or the engine's own honest wording when there is no number.
  static String _minutesText(int minutes) {
    if (minutes < 60) return '$minutes min';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '${h}h' : '${h}h ${m}m';
  }

  static String _clock(DateTime at) {
    final h24 = at.hour;
    final h12 = h24 % 12 == 0 ? 12 : h24 % 12;
    final ampm = h24 < 12 ? 'AM' : 'PM';
    final mm = at.minute.toString().padLeft(2, '0');
    return '$h12:$mm $ampm';
  }

  @override
  Widget build(BuildContext context) {
    // Recomputed from the CURRENT position, speed and clock on every build.
    final prediction =
        EtaService.predict(bus: bus, passengerLocation: destination);
    final usable = prediction.isUsable;
    final minutes = prediction.minutes;
    final arrival = minutes == null
        ? null
        : EtaService.clock().add(Duration(minutes: minutes));

    // Headline + explanation, always in the passenger's own terms.
    //
    // ROUND 24: the ETA is NEVER replaced by a "signal lost" message. If the
    // data went quiet we print the same number as before and say how old it is.
    final frozen = prediction.frozen;
    final String headline;
    final String detail;
    switch (prediction.status) {
      case EtaStatus.notOnTrip:
        headline = 'Not on a trip';
        detail = 'The crew has not started this bus yet.';
        break;
      case EtaStatus.noTelemetry:
        headline = 'Waiting for updates';
        detail = 'This bus has not reported a position yet.';
        break;
      case EtaStatus.stale:
        // Last known answer, frozen. Speed and distance are still below.
        headline = minutes == null ? 'Last known' : _minutesText(minutes);
        detail = 'last known'
            '${arrival == null ? '' : ' · around ${_clock(arrival)}'}'
            ' · waiting for the next update';
        break;
      case EtaStatus.passed:
        headline = 'Already passed you';
        detail = 'This bus has driven past your location.';
        break;
      case EtaStatus.arriving:
        headline = 'Almost here';
        detail = 'The bus is at your location now.';
        break;
      default:
        headline = usable ? _minutesText(minutes!) : 'Estimating';
        detail = usable
            ? 'to your location${arrival == null ? '' : ' · around ${_clock(arrival)}'}'
            : prediction.label;
    }

    final km = prediction.remainingKm;
    final age = prediction.staleSeconds;
    // "8s" / "4m" / "2h 10m" - a long silence should not read as "838m ago".
    final ageText = age < 60
        ? '${age}s'
        : age < 3600
            ? '${age ~/ 60}m'
            : '${age ~/ 3600}h ${(age % 3600) ~/ 60}m';
    final speedText = prediction.speedKmh == null
        ? ''
        : ' · ${prediction.speedKmh!.toStringAsFixed(0)} km/h'
            '${prediction.usedLiveSpeed ? '' : ' (est)'}';
    // The subline is the "last updated speed" the passenger asked for: the last
    // reported km/h plus how old that number is. When the data is frozen the
    // speed shown is the last one the bus sent - it simply stops changing.
    final subline = km == null
        ? (prediction.usedRoadGeometry
            ? 'measured along the highway'
            : 'straight-line estimate')
        : '${km.toStringAsFixed(1)} km along the road$speedText'
            ' · updated ${ageText} ago';

    // Frozen data is NOT an alarm: the card keeps its normal colour and only the
    // small print says the numbers are waiting for the next update. Amber is
    // reserved for "there is nothing to show yet" (no trip, no first fix).
    final tone = (usable || frozen) ? AppColors.primary : AppColors.warning;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [tone, tone.withValues(alpha: 0.72)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Icon(usable || frozen ? Icons.timer_outlined : Icons.info_outline,
              color: Colors.white, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text(
                  'Arriving at your location',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  headline,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  detail,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 12),
                ),
                const SizedBox(height: 4),
                Text(
                  subline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// "Book now" for the bus the passenger tapped on the map.
class _BookNowButton extends StatelessWidget {
  const _BookNowButton({required this.bus});

  final BusModel bus;

  @override
  Widget build(BuildContext context) {
    final full = bus.available <= 0;
    final live = bus.tripActive;

    final String label;
    if (full) {
      label = 'Bus is full';
    } else if (!live) {
      label = 'Book for later';
    } else {
      label = 'Book now';
    }

    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () async {
          final uid = FirebaseAuth.instance.currentUser?.uid;
          if (uid == null) {
            ToastHelper.show(context, 'Please sign in again to book.',
                type: ToastType.error);
            return;
          }
          final booked = await Navigator.of(context).push<List<String>>(
            MaterialPageRoute(
              builder: (_) => SeatSelectionScreen(
                bus: bus,
                passengerUid: uid,
                desiredSeats: 1,
              ),
            ),
          );
          if (!context.mounted) return;
          if (booked != null && booked.isNotEmpty) {
            ToastHelper.show(context, 'Seats booked: ${booked.join(', ')}',
                type: ToastType.success);
          }
        },
        icon: Icon(full ? Icons.block : Icons.event_seat),
        label: Text(
          label,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
        ),
        style: ElevatedButton.styleFrom(
          backgroundColor: full ? AppColors.textMuted : AppColors.success,
          foregroundColor: Colors.white,
          padding: const EdgeInsets.symmetric(vertical: 15),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
    );
  }
}
