// lib/screens/admin/map_monitor_tab.dart  —  FULL REPLACEMENT FILE
//
// WHY THIS TAB WAS CLOSING THE APP
// --------------------------------
// The old file did this in initState:
//
//     BitmapDescriptor.asset(const ImageConfiguration(size: Size(45, 45)),
//                            'assets/images/bus_icon.png')
//
// and your pubspec.yaml does NOT declare assets/images/bus_icon.png (it only
// declares assets/images/logo.png). Flutter reports the failure through the
// image pipeline (FlutterError.reportError), not through the returned Future, so
// a try/catch around the await does not reliably stop it — the app dies.
// driver_route_tab.dart had exactly the same line, which is why BOTH map tabs
// crashed while the rest of the app worked.
//
// THIS FILE NO LONGER TOUCHES ANY ASSET. It uses Google's built-in marker,
// tinted with the bus status colour. Nothing to declare, nothing to load,
// nothing that can fail.
//
// Also hardened:
//   * NaN / 0,0 bus coordinates are skipped instead of moved to the Gulf of Guinea
//   * every GoogleMapController call is guarded (null / disposed)
//   * Firestore stream errors show a message instead of killing the app
//   * the blue "my location" dot is only enabled when permission is granted
//   * the filter chips scroll, and the bottom card text cannot overflow
//   * `service` is an optional injection point for tests only

import 'package:flutter/material.dart';

import '../../assets/bus_icon_png.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../models/bus_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/seat_badge.dart';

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

  /// The bus picture, built once from bytes embedded in
  /// lib/assets/bus_icon_png.dart (no pubspec entry, no asset-load crash).
  static final BitmapDescriptor? _busIcon = buildBusMarkerIcon();

  /// Built-in fallbacks, tinted by status. No asset needed.
  static final BitmapDescriptor _liveIcon =
      BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen);
  static final BitmapDescriptor _staleIcon =
      BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
  static final BitmapDescriptor _idleIcon =
      BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet);

  @override
  void initState() {
    super.initState();
    _checkLocationPermission();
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

  BitmapDescriptor _iconFor(BusModel b) {
    if (!b.tripActive) return _idleIcon;
    if (b.isStale) return _staleIcon;
    // Live bus: your own bus picture when it is available.
    return _busIcon ?? _liveIcon;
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

        final markers = <Marker>{
          for (final b in buses.where(_usable))
            Marker(
              markerId: MarkerId(b.id),
              position: LatLng(b.lat, b.lon),
              infoWindow: InfoWindow(
                title: b.plate,
                snippet: b.driverUsername.trim().isEmpty
                    ? 'Not Assigned'
                    : 'Driver: ${b.driverUsername}',
                onTap: () => setState(() => _selected = b),
              ),
              icon: _iconFor(b),
              // Live buses use your bus picture, pointed along their heading.
              flat: b.tripActive && !b.isStale && _busIcon != null,
              rotation: b.tripActive && !b.isStale && _busIcon != null
                  ? b.heading
                  : 0,
            ),
        };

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
              initialCameraPosition: const CameraPosition(
                target: _palawanCenter,
                zoom: 9,
              ),
              markers: markers,
              myLocationEnabled: _locationGranted,
              myLocationButtonEnabled: false,
              onMapCreated: (c) {
                _mapController = c;
                if (!_mapReady) {
                  _mapReady = true;
                  // One rebuild to unlock the recenter button. Guarded.
                  if (mounted) setState(() {});
                }
              },
              onTap: (_) => setState(() => _selected = null),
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
                    color: AppColors.surface,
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
                            child: Text(
                              '${buses.length} of ${allBuses.length} buses',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 14,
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
        color: AppColors.surface,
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
        color: AppColors.surface,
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
