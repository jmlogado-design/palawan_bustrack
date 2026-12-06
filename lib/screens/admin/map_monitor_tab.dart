// lib/screens/admin/map_monitor_tab.dart  —  FULL REPLACEMENT FILE
//
// ROUND-42 — BUILD BADGE ADDED.
// The filter card now shows "r42 · 30 px" next to the recenter button. That is
// a stamp of the code that is actually running: if you cannot see it on the Map
// tab, the app you opened was not compiled from this file, and no marker change
// can appear there. Install first, then look for the badge.
//
// ROUND-41 — THE BUS ICON NO LONGER CHANGES SIZE WHEN YOU ZOOM.
//
// Round 39 made the picture smaller by resizing the bitmap before handing it to
// BitmapDescriptor. That fixed the starting size, but the picture still belonged
// to the map: on the web build the map rescales marker artwork when the zoom
// changes, so the icon grew again the moment you scrolled or pinched.
//
// So the bus is NOT a Marker any more. It is a small Flutter widget drawn on top
// of the map at the bus's projected screen position:
//
//   * the size is in logical pixels, so nothing the map does can stretch it —
//     kAdminBusMarkerSize is the same at zoom 6 and at zoom 18;
//   * it is smaller (30 px instead of 48), so it stops covering the corridor;
//   * it still turns to the bus's heading, and the ring still shows the status
//     colour (green live, amber stale, grey idle);
//   * tapping it opens the same bus card as before.
//
// HOW THE POSITION IS WORKED OUT
// Latitudes and longitudes are projected with the same Web-Mercator formula
// Google uses, relative to the camera target, so the icon sits exactly on the
// bus at every zoom. On the web build one Mercator world is 256 px at zoom 0; on
// Android the map works in device pixels, so _calibrate() measures the real
// factor once from two known points and corrects it. Nothing is scaled: only the
// position is projected, the icon itself never changes size.
//
// Camera rotation and tilt are switched off on this screen so the projection
// stays exact — an admin monitor is a flat, north-up plan view anyway.
//
// Older history, still true:
//   * no asset is loaded (the picture ships as bytes in
//     lib/assets/bus_icon_png.dart), so there is no "Unable to load asset"
//     failure path — that is what used to close the whole app;
//   * NaN / 0,0 coordinates are skipped instead of dropped in the Gulf of Guinea;
//   * every GoogleMapController call is guarded;
//   * stream errors show a message instead of killing the app;
//   * the map is never replaced by a spinner (that destroyed the platform view);
//   * `service` is an optional injection point for tests only.

import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../assets/bus_icon_png.dart';
import '../../models/bus_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/seat_badge.dart';

/// ROUND-41 — HOW BIG THE BUS ICON IS ON THE ADMIN MAP.
///
/// This is a SCREEN size, not a map size. It is the same at every zoom level,
/// because the icon is a Flutter widget drawn over the map instead of a marker
/// owned by the map. 30 px is a little under a third of an inch on a desktop
/// browser (96 CSS px = 1 inch) — small enough to leave the corridor readable,
/// big enough to tap.
///
/// Want it another size? Change only this number:
///
///     22 = tiny    26 = small    30 = current    38 = bigger    48 = 0.5 inch
const double kAdminBusMarkerSize = 30;

/// The picture itself, decoded once. The same byte list every time, so the
/// Flutter image cache holds one copy however many buses are on the map.
final MemoryImage _busPicture = MemoryImage(kBusIconBytes);

enum BusFilter { all, live, idle, offline }

class MapMonitorTab extends StatefulWidget {
  const MapMonitorTab({super.key, this.service});

  /// Optional injection point (tests / previews). Leave null in the app.
  final FirestoreService? service;

  @override
  State<MapMonitorTab> createState() => _MapMonitorTabState();
}

class _MapMonitorTabState extends State<MapMonitorTab> {
  late final FirestoreService _svc = widget.service ?? FirestoreService();

  /// Created ONCE. `streamBuses()` opens a new Firestore listener per call, so
  /// calling it inside build() re-subscribed on every frame and dropped the
  /// StreamBuilder back to ConnectionState.waiting, which unmounted the map.
  late final Stream<List<BusModel>> _busStream = _svc.streamBuses();

  GoogleMapController? _mapController;
  bool _mapReady = false;
  BusModel? _selected;
  BusFilter _filter = BusFilter.all;
  bool _locationGranted = false;

  static const LatLng _palawanCenter = LatLng(9.7392, 118.7353);

  // ---- ROUND-41: camera + projection state for the screen-space icons ----

  /// The camera the map starts with. Also the seed value of [_camera].
  static const CameraPosition _initialCamera =
      CameraPosition(target: _palawanCenter, zoom: 9);

  /// The live camera. The map writes to it and the icon layer listens to it, and
  /// NOTHING here calls setState — panning and zooming reposition the icons
  /// without rebuilding the GoogleMap widget underneath them.
  final ValueNotifier<CameraPosition> _camera =
      ValueNotifier<CameraPosition>(_initialCamera);

  /// Logical px for one Mercator world at zoom 0. 256 on web and iOS; Android
  /// works in device pixels, so [_calibrate] measures the real number once.
  double _worldPxAtZoom0 = 256;

  bool _calibrating = false;

  @override
  void initState() {
    super.initState();
    _checkLocationPermission();
  }

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  // --------------------------------------------------------------- projection

  static double _worldX(double lon) => (lon + 180.0) / 360.0;

  static double _worldY(double lat) {
    final clamped = lat < -85.05112878
        ? -85.05112878
        : (lat > 85.05112878 ? 85.05112878 : lat);
    final rad = clamped * math.pi / 180.0;
    final merc = math.log(math.tan(math.pi / 4.0 + rad / 2.0));
    return (1.0 - merc / math.pi) / 2.0;
  }

  /// Where [lat], [lon] sits inside the map view, in logical pixels.
  ///
  /// Only the POSITION is projected. Whatever [cam.zoom] is, the icon drawn
  /// there is [kAdminBusMarkerSize] px — that is the whole point of this round.
  Offset _toScreen(double lat, double lon, CameraPosition cam, Size viewport) {
    final worldPx = _worldPxAtZoom0 * math.pow(2.0, cam.zoom).toDouble();
    var dx = (_worldX(lon) - _worldX(cam.target.longitude)) * worldPx;
    var dy = (_worldY(lat) - _worldY(cam.target.latitude)) * worldPx;

    // Rotation is disabled on this screen, but honour it if it ever is not.
    final bearing = cam.bearing * math.pi / 180.0;
    if (bearing.abs() > 0.000001) {
      final c = math.cos(-bearing);
      final sn = math.sin(-bearing);
      final rx = dx * c - dy * sn;
      final ry = dx * sn + dy * c;
      dx = rx;
      dy = ry;
    }

    return Offset(viewport.width / 2.0 + dx, viewport.height / 2.0 + dy);
  }

  /// Measures how many logical pixels one Mercator world really is on this
  /// device, using two points half a degree of longitude apart. The distance
  /// between their screen positions does not depend on rotation, so this is safe
  /// whatever the camera bearing is. If the platform refuses the query, the 256
  /// default stays and the web build is still exact.
  Future<void> _calibrate() async {
    final c = _mapController;
    if (c == null || _calibrating) return;
    _calibrating = true;
    try {
      final cam = _camera.value;
      final a = LatLng(cam.target.latitude, cam.target.longitude);
      final b = LatLng(cam.target.latitude, cam.target.longitude + 0.5);
      final pa = await c.getScreenCoordinate(a);
      final pb = await c.getScreenCoordinate(b);
      final dx = (pb.x - pa.x).toDouble();
      final dy = (pb.y - pa.y).toDouble();
      final dist = math.sqrt(dx * dx + dy * dy);
      if (!mounted) return;
      if (dist > 1.0) {
        // Half a degree of longitude is 1/720 of a full Mercator world.
        final measured = dist * 720.0;
        final raw = measured / math.pow(2.0, cam.zoom).toDouble();

        // A raw measurement is not trusted on its own: some platforms answer in
        // logical pixels, some in device pixels. Both answers are known, so the
        // measurement only ever SNAPS to one of them - 256 (web, iOS) or
        // 256 x devicePixelRatio (Android). Anything else keeps the web default.
        if (raw.isFinite) {
          final dpr = MediaQuery.maybeOf(context)?.devicePixelRatio ?? 1.0;
          final candidates = <double>[256.0];
          if ((dpr - 1.0).abs() > 0.05) {
            candidates.add(256.0 * dpr);
          }
          double best = 256.0;
          double bestDelta = double.infinity;
          for (final candidate in candidates) {
            final d = (raw - candidate).abs();
            if (d < bestDelta) {
              bestDelta = d;
              best = candidate;
            }
          }
          if (bestDelta / best <= 0.06 && (best - _worldPxAtZoom0).abs() > 0.5) {
            _worldPxAtZoom0 = best;
            if (mounted) setState(() {});
          }
        }
      }
    } catch (_) {
      // Projection unavailable: keep the 256 default that the web build uses.
    } finally {
      _calibrating = false;
    }
  }

  Future<void> _checkLocationPermission() async {
    bool granted = false;
    try {
      granted = (await Permission.locationWhenInUse.status).isGranted;
    } catch (_) {
      granted = false;
    }
    if (!mounted) return;
    setState(() => _locationGranted = granted);
  }

  /// IMPORTANT: this used to accept any coordinate, so a bus whose document had
  /// no `lat`/`lon` was plotted at the Puerto Princesa default and every driver
  /// looked parked there. Now a bus with no fix is simply not plotted.
  bool _usable(BusModel b) => b.hasLocation;

  List<BusModel> _applyFilter(List<BusModel> buses) {
    switch (_filter) {
      case BusFilter.all:
        return buses;
      case BusFilter.live:
        return buses.where((b) => b.tripActive && !b.isStale).toList();
      case BusFilter.idle:
        return buses.where((b) => !b.tripActive).toList();
      case BusFilter.offline:
        return buses.where((b) => b.tripActive && b.isStale).toList();
    }
  }

  Color _markerColor(BusModel b) {
    if (!b.tripActive) return AppColors.textSecondary;
    if (b.isStale) return AppColors.warning;
    return AppColors.success;
  }

  void _recenter() {
    final c = _mapController;
    if (c == null || !_mapReady) return;
    try {
      c.animateCamera(CameraUpdate.newLatLngZoom(_palawanCenter, 10));
    } catch (_) {
      // Map disposed / not ready: ignore.
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BusModel>>(
      // Cached stream (see _busStream): NEVER call _svc.streamBuses() here.
      stream: _busStream,
      builder: (context, snap) {
        final allBuses = snap.data ?? const <BusModel>[];

        // "waiting" is only meaningful before the first snapshot.
        final loading =
            snap.connectionState == ConnectionState.waiting && !snap.hasData;
        final failed = snap.hasError;
        final empty = !loading && !failed && allBuses.isEmpty;

        final buses = _applyFilter(allBuses);

        // ROUND-38: a bus with no GPS fix has no marker - correct, because
        // plotting it would drop it on the Puerto Princesa placeholder. But it
        // must not disappear from the monitor either: it is listed in the
        // fleet strip below with its driver, speed and seats, and tapping it
        // opens the same card the marker opens.
        final located = buses.where(_usable).toList();
        final unlocated = buses.where((b) => !_usable(b)).toList();

        // ROUND-41: there are no bus Markers any more. A marker belongs to the
        // map, and the map rescales marker artwork when the zoom changes. The
        // buses are drawn by _BusMarkerLayer further down this Stack, in screen
        // space, at a fixed size.

        // Keep the inspected card honest: if that bus disappears from the
        // stream, do not keep showing stale numbers for it.
        final selected = _selected == null
            ? null
            : buses.where((b) => b.id == _selected!.id).isEmpty
                ? null
                : _selected;

        return Stack(
          children: [
            // ALWAYS mounted. Loading / empty / error are overlays above it.
            // Returning a different widget (spinner, EmptyState) in place of the
            // map destroys the Android platform view; the next snapshot builds
            // a new one, which is exactly the
            // "Hosting view in view hierarchy for platform view: 0..53" spam,
            // the skipped frames and the eventual lost connection.
            GoogleMap(
              initialCameraPosition: _initialCamera,
              // No bus markers: see _BusMarkerLayer below.
              markers: const <Marker>{},
              myLocationEnabled: _locationGranted,
              myLocationButtonEnabled: false,
              // ROUND-41: a flat, north-up view, so the projection that places
              // the bus icons stays exact at every zoom and heading.
              rotateGesturesEnabled: false,
              tiltGesturesEnabled: false,
              // Every camera change repositions the icons. This only rebuilds the
              // tiny icon layer, never the map itself.
              onCameraMove: (pos) => _camera.value = pos,
              onCameraIdle: _calibrate,
              onMapCreated: (c) {
                _mapController = c;
                if (!_mapReady) {
                  _mapReady = true;
                  // One rebuild to unlock the recenter button. Guarded.
                  if (mounted) setState(() {});
                }
                // Measure the real world size once the map exists.
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _calibrate();
                });
              },
              onTap: (_) => setState(() => _selected = null),
            ),

            // ---------------- Bus icons, fixed size, drawn by us -------------
            // Positioned.fill inside this Stack, so the layer covers the map
            // exactly. Empty areas do not swallow taps: only the icons do.
            if (located.isNotEmpty)
              _BusMarkerLayer(
                camera: _camera,
                buses: located,
                selectedId: selected?.id,
                colorOf: _markerColor,
                project: _toScreen,
                onTap: (b) => setState(() => _selected = b),
              ),

            // ---------------- Filter bar ----------------
            if (!loading && !failed && !empty)
              Positioned(
                top: 16,
                left: 16,
                right: 16,
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceSolid,
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.1),
                        blurRadius: 12,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.directions_bus,
                              color: AppColors.primary, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${located.length} of ${allBuses.length} '
                                  'buses on the map',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    fontSize: 14,
                                  ),
                                ),
                                if (unlocated.isNotEmpty)
                                  Text(
                                    '${unlocated.length} without a GPS fix — '
                                    'in the strip below',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: AppColors.warning,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          // ROUND-42 — BUILD BADGE.
                          // A visible stamp of the code that is actually
                          // running. If this is not on your screen, the app you
                          // are looking at was not built from this file (old
                          // service worker, old deploy, or another project
                          // folder) - it is not a marker problem.
                          Container(
                            margin: const EdgeInsets.only(left: 4),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: AppColors.primary.withValues(alpha: 0.35),
                              ),
                            ),
                            child: const Text(
                              'r42 · 30 px',
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.my_location,
                                color: AppColors.primary, size: 20),
                            onPressed: _recenter,
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final f in BusFilter.values)
                              Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: _filterChip(f),
                              ),
                          ],
                        ),
                      ),

                      // ROUND-38 — the fleet strip lives INSIDE this card, so
                      // it can never overlap the filter bar whatever height the
                      // header ends up with. One chip per bus, located or not:
                      // plate, speed, seats. A bus with no GPS fix has no
                      // marker, so this is the only way the admin can reach it.
                      if (buses.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _FleetStrip(
                          buses: buses,
                          selectedId: selected?.id,
                          colorOf: _markerColor,
                          onTap: (b) => setState(() => _selected = b),
                        ),
                      ],
                    ],
                  ),
                ),
              ),

            // ---------------- Bottom card ----------------
            if (selected != null)
              Positioned(
                bottom: 16,
                left: 16,
                right: 16,
                child: _SelectedBusCard(
                  bus: selected,
                  statusColor: _markerColor(selected),
                  onClose: () => setState(() => _selected = null),
                ),
              ),

            if (loading)
              const _MapOverlay(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Loading buses…'),
                  ],
                ),
              )
            else if (failed)
              const _MapOverlay(
                child: EmptyState(
                  icon: Icons.cloud_off,
                  title: 'Cannot load buses',
                  message: 'Check your internet connection and try again.',
                ),
              )
            else if (empty)
              const _MapOverlay(
                child: EmptyState(
                  icon: Icons.map_outlined,
                  title: 'No buses to monitor',
                  message: 'Add a bus from the Buses tab to see it here.',
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _filterChip(BusFilter f) {
    final selected = _filter == f;
    final (label, color, icon) = switch (f) {
      BusFilter.all => ('All', AppColors.primary, Icons.apps),
      BusFilter.live => ('Live', AppColors.success, Icons.play_circle),
      BusFilter.idle =>
        ('Idle', AppColors.textSecondary, Icons.pause_circle),
      BusFilter.offline => ('Offline', AppColors.warning, Icons.cloud_off),
    };

    return FilterChip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: selected ? Colors.white : color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : color,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
      selected: selected,
      onSelected: (_) => setState(() => _filter = f),
      backgroundColor: color.withValues(alpha: 0.1),
      selectedColor: color,
      showCheckmark: false,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: color.withValues(alpha: 0.4)),
      ),
    );
  }
}

/// Full-bleed sheet drawn OVER the live map (never replaces it).
class _MapOverlay extends StatelessWidget {
  final Widget child;
  const _MapOverlay({required this.child});

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: ColoredBox(
        color: AppColors.surfaceSolid,
        child: Center(child: child),
      ),
    );
  }
}

/// The tap-to-inspect card. All text is constrained so it cannot overflow on a
/// narrow phone.
class _SelectedBusCard extends StatelessWidget {
  const _SelectedBusCard({
    required this.bus,
    required this.statusColor,
    required this.onClose,
  });

  final BusModel bus;
  final Color statusColor;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final hasDriver = bus.driverUsername.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceSolid,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.15),
            blurRadius: 16,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Flexible(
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
              const SizedBox(width: 8),
              SeatBadge(bus: bus),
              const Spacer(),
              IconButton(
                icon: const Icon(Icons.close, size: 20),
                onPressed: onClose,
              ),
            ],
          ),
          Text(
            bus.route,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _Chip(
                icon: hasDriver
                    ? Icons.person_outline
                    : Icons.person_off_outlined,
                label: hasDriver ? 'Driver: ${bus.driverUsername}' : 'Not Assigned',
                color: hasDriver ? AppColors.primary : AppColors.danger,
              ),
              _Chip(
                icon: Icons.circle,
                label: !bus.tripActive
                    ? 'Idle'
                    : (bus.isStale ? 'Stale' : 'Live'),
                color: statusColor,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _InfoTile(
                  icon: Icons.event_seat,
                  value: '${bus.available}/${bus.capacity}',
                  label: 'Seats',
                ),
              ),
              Expanded(
                child: _InfoTile(
                  icon: Icons.speed,
                  value: '${bus.speed.toStringAsFixed(0)} km/h',
                  label: 'Speed',
                ),
              ),
              Expanded(
                child: _InfoTile(
                  icon: Icons.place_outlined,
                  value: bus.nextStop,
                  label: 'Next Stop',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// ROUND-38 — the fleet strip.
///
/// A horizontal row of one chip per bus: plate, speed, seats, and a status dot.
/// Buses whose document carries no GPS fix are included on purpose (they have
/// no map marker), marked with a crossed-out location icon, so the monitor can
/// still see that the bus exists, who drives it, how fast it last reported and
/// how many seats are free.
class _FleetStrip extends StatelessWidget {
  const _FleetStrip({
    required this.buses,
    required this.selectedId,
    required this.colorOf,
    required this.onTap,
  });

  final List<BusModel> buses;
  final String? selectedId;
  final Color Function(BusModel) colorOf;
  final ValueChanged<BusModel> onTap;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 54,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: buses.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final bus = buses[i];
          final colour = colorOf(bus);
          final isSelected = bus.id == selectedId;
          final located = bus.hasLocation;

          return GestureDetector(
            onTap: () => onTap(bus),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected
                    ? colour.withValues(alpha: 0.16)
                    : AppColors.surfaceSolid,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isSelected ? colour : AppColors.border,
                  width: isSelected ? 1.6 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    located
                        ? Icons.directions_bus
                        : Icons.location_off_outlined,
                    size: 16,
                    color: located ? colour : AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        bus.plate,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        located
                            ? '${bus.speed.toStringAsFixed(0)} km/h · '
                                '${bus.available}/${bus.capacity}'
                            : '${bus.hasFix ? "placeholder fix" : "no GPS yet"}'
                                ' · ${bus.available}/${bus.capacity}',
                        style: TextStyle(
                          fontSize: 10,
                          color: located
                              ? AppColors.textSecondary
                              : AppColors.warning,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Chip extends StatelessWidget {
  const _Chip({required this.icon, required this.label, required this.color});

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: color,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: AppColors.primary),
        const SizedBox(height: 4),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
        Text(
          label,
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

/// ROUND-41 — the bus icons, drawn over the map in SCREEN space.
///
/// This is what makes the size independent of the zoom: a widget is measured in
/// logical pixels, and no camera change can rescale it. The map only tells us
/// where to put it, through [project].
///
/// It listens to the camera through a ValueListenable, so a pan or a pinch
/// rebuilds this layer alone — the GoogleMap widget itself is left alone, which
/// is what keeps the map smooth on the web build.
class _BusMarkerLayer extends StatelessWidget {
  const _BusMarkerLayer({
    required this.camera,
    required this.buses,
    required this.selectedId,
    required this.colorOf,
    required this.project,
    required this.onTap,
  });

  final ValueListenable<CameraPosition> camera;
  final List<BusModel> buses;
  final String? selectedId;
  final Color Function(BusModel) colorOf;
  final Offset Function(double lat, double lon, CameraPosition cam, Size viewport)
      project;
  final ValueChanged<BusModel> onTap;

  /// Tap area around each icon. Bigger than the picture so it is comfortable to
  /// hit with a mouse, and still fixed in size.
  static const double _hit = kAdminBusMarkerSize + 16;

  @override
  Widget build(BuildContext context) {
    return Positioned.fill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final viewport = constraints.biggest;
          return ValueListenableBuilder<CameraPosition>(
            valueListenable: camera,
            builder: (context, cam, _) {
              final dots = <Widget>[];
              for (final bus in buses) {
                final p = project(bus.lat, bus.lon, cam, viewport);
                // Skip anything far outside the view: no point building a widget
                // nobody can see.
                if (p.dx < -_hit ||
                    p.dy < -_hit ||
                    p.dx > viewport.width + _hit ||
                    p.dy > viewport.height + _hit) {
                  continue;
                }
                dots.add(
                  Positioned(
                    left: p.dx - _hit / 2.0,
                    top: p.dy - _hit / 2.0,
                    width: _hit,
                    height: _hit,
                    child: _BusDot(
                      bus: bus,
                      colour: colorOf(bus),
                      selected: bus.id == selectedId,
                      onTap: () => onTap(bus),
                    ),
                  ),
                );
              }
              return Stack(children: dots);
            },
          );
        },
      ),
    );
  }
}

/// One bus: the picture, turned to the heading, inside a status ring.
///
/// Its size comes from [kAdminBusMarkerSize] and from nothing else — not the
/// zoom, not the viewport, not the number of buses on screen.
class _BusDot extends StatelessWidget {
  const _BusDot({
    required this.bus,
    required this.colour,
    required this.selected,
    required this.onTap,
  });

  final BusModel bus;
  final Color colour;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final live = bus.tripActive && !bus.isStale;
    final heading = bus.heading.isFinite ? bus.heading : 0.0;
    final pictureSize = kAdminBusMarkerSize - 10.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Center(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: kAdminBusMarkerSize,
          height: kAdminBusMarkerSize,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colour.withValues(alpha: 0.18),
            border: Border.all(
              color: colour,
              width: selected ? 2.4 : 1.4,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: selected ? 0.28 : 0.16),
                blurRadius: selected ? 10 : 5,
              ),
            ],
          ),
          child: Center(
            // A live bus points where it is going; an idle or stale one sits
            // upright, because its last heading is not worth trusting.
            child: Transform.rotate(
              angle: live ? heading * math.pi / 180.0 : 0.0,
              child: Image(
                image: _busPicture,
                width: pictureSize,
                height: pictureSize,
                fit: BoxFit.contain,
                filterQuality: FilterQuality.medium,
                gaplessPlayback: true,
                errorBuilder: (context, error, stack) => Icon(
                  Icons.directions_bus,
                  size: pictureSize - 2,
                  color: colour,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
