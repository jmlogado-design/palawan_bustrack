// lib/screens/driver/driver_route_tab.dart
//
// ROUND-7: passenger pins. The personnel of a bus now sees, on this map, the
// passengers who (a) have a booking on THIS bus and (b) pressed
// "I'm waiting for the bus" on their ticket. Each pin shows the passenger's
// name, seats booked, boarding point and how far they are from the bus.
// Nothing is shown for other buses, and nothing is published unless the
// passenger asked for it. See lib/services/passenger_location_service.dart.  —  FULL REPLACEMENT FILE
//
// WHAT WAS CRASHING THE APP
// -------------------------
// The old file called, in initState:
//
//     BitmapDescriptor.asset(const ImageConfiguration(size: Size(45, 45)),
//                            'assets/images/bus_icon.png')
//
// but pubspec.yaml only declares:  assets: - assets/images/logo.png
// `bus_icon.png` is NOT declared, so that call throws "Unable to load asset".
// It runs from initState without being awaited and without a try/catch, so the
// exception escapes as an unhandled async error the moment the tab is opened —
// the app is killed before the map ever draws.
// (passenger/tracker_tab.dart and admin/map_monitor_tab.dart have the same bug,
//  with bus_icon.png and user_icon.png.)
//
// This file therefore:
//   * never depends on an asset: it uses Google's built-in marker and colours it
//     with defaultMarkerWithHue, so it works with NO png files at all
//   * still uses your custom bus_icon.png IF you declare it (try/catch fallback)
//   * guards every controller call (map not ready / disposed)
//   * only enables the blue "my location" dot when permission is actually granted
//   * handles Firestore stream errors instead of dying
//   * guards NaN / 0,0 coordinates
//
// PREFERRED ONE-LINE FIX FOR THE ASSETS (fixes all three map tabs at once) —
// in pubspec.yaml replace:
//     assets:
//       - assets/images/logo.png
//   with:
//     assets:
//       - assets/images/
// then: flutter clean && flutter pub get

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../assets/bus_icon_png.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:permission_handler/permission_handler.dart';

import 'dart:async';

import '../../models/bus_model.dart';
import '../../models/passenger_ping.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/location_service.dart';
import '../../services/passenger_location_service.dart';
import '../../utils/constants.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/map_markers.dart';
import '../../widgets/toast_helper.dart';

class DriverRouteTab extends StatefulWidget {
  final AppUser user;

  /// Optional injection point (tests / previews). Normal use: leave it null and
  /// the tab creates its own service.
  final FirestoreService? service;

  /// Optional injection point for the passenger pins (tests / previews).
  final PassengerLocationService? passengerLocationService;

  const DriverRouteTab({
    super.key,
    required this.user,
    this.service,
    this.passengerLocationService,
  });

  @override
  State<DriverRouteTab> createState() => _DriverRouteTabState();
}

class _DriverRouteTabState extends State<DriverRouteTab> {
  static const LatLng _palawanFallback = LatLng(9.7392, 118.7353);

  late final FirestoreService _svc = widget.service ?? FirestoreService();

  /// Created ONCE. `streamBuses()` hands out a fresh Firestore listener on every
  /// call, so calling it inside build() resubscribed the StreamBuilder on every
  /// frame, dropped back to ConnectionState.waiting, and unmounted the map.
  late final Stream<List<BusModel>> _busStream = _svc.streamBuses();

  GoogleMapController? _mapController;
  bool _mapReady = false;

  bool _locationGranted = false;

  String? _busId;
  bool _centeredOnce = false;

  // ---------------- passenger pins ----------------
  late final PassengerLocationService _pings =
      widget.passengerLocationService ?? PassengerLocationService();

  StreamSubscription<List<PassengerPing>>? _pingSub;
  String? _pingBusId;
  List<PassengerPing> _waiting = const [];
  String? _selectedPingUid;

  /// ROUND-16: the passenger card used to vanish ~0.2 s after it appeared,
  /// because the ping stream re-emits and the selection was dropped the moment
  /// the uid was missing from one single emission. The card now keeps its own
  /// copy of the ping and stays until the crew closes it (or the passenger has
  /// really been gone for [goneGrace]).
  PassengerPing? _selectedPingSnapshot;
  DateTime? _selectionLostAt;
  static const Duration goneGrace = Duration(seconds: 25);

  /// The phone's own last fix, mirrored by LocationService while live. Used so
  /// this map follows the vehicle immediately instead of waiting for Firestore.
  Position? _ownFix;

  /// ROUND-14: a waiting passenger is drawn with the passenger picture from
  /// assets/images/user_icon.png (shared with the passenger's own map through
  /// lib/widgets/map_markers.dart). The rose pin is only the fallback for when
  /// that picture cannot be loaded, so a passenger is never invisible.
  BitmapDescriptor? _passengerIcon;
  static final BitmapDescriptor _fallbackPassengerIcon =
      BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRose);

  /// Start (or restart) listening for the passengers of [busId].
  void _listenForPassengers(String busId) {
    // Re-subscribe only when the bus changes (e.g. the admin reassigns it).
    if (_pingSub != null && _pingBusId == busId) return;
    _pingSub?.cancel();
    _pingBusId = busId;
    if (mounted && _waiting.isNotEmpty) setState(() => _waiting = const []);
    _pingSub = _pings.streamWaitingForBus(busId).listen(
      (list) {
        if (!mounted) return;
        setState(() {
          _waiting = list;
          final uid = _selectedPingUid;
          if (uid == null) return;

          final still = <PassengerPing>[];
          for (final p in list) {
            if (p.uid == uid) still.add(p);
          }

          if (still.isNotEmpty) {
            // Refresh the details, keep the card open.
            _selectedPingSnapshot = still.first;
            _selectionLostAt = null;
          } else {
            // One emission without them is NOT a reason to close: the passenger
            // may simply be between pings. Only close after a grace period.
            _selectionLostAt ??= DateTime.now();
          }
        });
        _closeIfGoneTooLong();
      },
      onError: (Object _) {
        // A failed query must never take the map down.
        if (mounted) setState(() => _waiting = const []);
      },
    );
  }

  /// Closes the card only when the passenger has been absent long enough.
  void _closeIfGoneTooLong() {
    final lostAt = _selectionLostAt;
    if (lostAt == null || !mounted) return;
    if (DateTime.now().difference(lostAt) < goneGrace) return;
    setState(() {
      _selectedPingUid = null;
      _selectedPingSnapshot = null;
      _selectionLostAt = null;
    });
  }

  void _selectPassenger(PassengerPing p) {
    setState(() {
      _selectedPingUid = p.uid;
      _selectedPingSnapshot = p;
      _selectionLostAt = null;
    });
  }

  void _clearPassenger() {
    setState(() {
      _selectedPingUid = null;
      _selectedPingSnapshot = null;
      _selectionLostAt = null;
    });
  }

  @override
  void dispose() {
    _pingSub?.cancel();
    LocationService.liveFix.removeListener(_onOwnFix);
    super.dispose();
  }

  void _onOwnFix() {
    final fix = LocationService.liveFix.value;
    if (!mounted || fix == null) return;
    setState(() => _ownFix = fix);
  }

  PassengerPing? get _selectedPing {
    final uid = _selectedPingUid;
    if (uid == null) return null;
    for (final p in _waiting) {
      if (p.uid == uid) return p;
    }
    // Stream between emissions: keep showing the last known details instead of
    // snapping the card shut.
    return _selectedPingSnapshot;
  }

  Future<void> _markPickedUp(PassengerPing ping) async {
    _clearPassenger();
    await _pings.markPickedUp(uid: ping.uid, busId: ping.busId);
    if (!mounted) return;
    ToastHelper.show(context, '${ping.name} marked as picked up',
        type: ToastType.success);
  }

  @override
  void initState() {
    super.initState();
    _checkLocationPermission();
    _loadPassengerIcon();
    _ownFix = LocationService.liveFix.value;
    LocationService.liveFix.addListener(_onOwnFix);
  }

  Future<void> _loadPassengerIcon() async {
    final icon = await MapMarkers.loadPassengerIcon();
    if (!mounted || icon == null) return;
    setState(() => _passengerIcon = icon);
  }

  /// Location permission drives the blue "my location" dot only. Nothing here
  /// loads an asset — see the note at the top of this file for why.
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

  /// The bus picture, shared with the passenger map (round 14).
  BitmapDescriptor get _busIcon => MapMarkers.busIcon;

  /// A bus with no GPS fix yet is NOT at Puerto Princesa - see BusModel.hasLocation.
  ///
  /// ROUND-16: the crew's own phone counts as a fix too, so the marker appears
  /// the instant Go Live publishes and then follows the phone even while the
  /// Firestore document is still catching up.
  bool _hasUsableCoords(BusModel bus) => bus.hasLocation || _ownFix != null;

  /// Where to draw this bus. For the crew's own vehicle the live fix from this
  /// phone wins over the (slightly older) Firestore value.
  LatLng _positionOf(BusModel bus) {
    final mine = _ownFix;
    if (mine != null && bus.tripActive) {
      return LatLng(mine.latitude, mine.longitude);
    }
    return LatLng(bus.lat, bus.lon);
  }

  /// Heading used for the rotated bus picture: the phone's own bearing when we
  /// have it, otherwise whatever the document says.
  double _headingOf(BusModel bus) {
    final mine = _ownFix;
    if (mine != null && bus.tripActive) return mine.heading;
    return bus.heading;
  }

  void _centerOnBus(BusModel bus) {
    final controller = _mapController;
    if (controller == null || !_mapReady) return;
    if (!_hasUsableCoords(bus)) return; // nothing to centre on yet
    try {
      controller.animateCamera(
        CameraUpdate.newLatLngZoom(_positionOf(bus), 15),
      );
    } catch (_) {
      // Map disposed or not ready yet: ignore.
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BusModel>>(
      // Cached stream (see _busStream). NEVER call _svc.streamBuses() here.
      stream: _busStream,
      builder: (context, snap) {
        final all = snap.data ?? const <BusModel>[];
        final mine = all
            // uid first, then username - see BusModel.isDrivenBy.
            .where((b) => b.isDrivenBy(
                uid: widget.user.uid, username: widget.user.username))
            .toList();
        final bus = mine.isEmpty ? null : mine.first;

        // "waiting" only means something before the FIRST snapshot arrives.
        final loading =
            snap.connectionState == ConnectionState.waiting && !snap.hasData;
        final failed = snap.hasError;

        if (bus != null && _busId != bus.id) {
          _busId = bus.id;
          // Subscribe to this bus's waiting passengers exactly once.
          _listenForPassengers(bus.id);
        }

        // Centre once, when the map really exists and we know where the bus is.
        if (bus != null && !_centeredOnce && _mapReady) {
          _centeredOnce = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _centerOnBus(bus);
          });
        }

        final markers = <Marker>{
          // No fix yet -> no marker at all. Plotting it would put your bus at
          // the Puerto Princesa placeholder, which is the bug you reported.
          if (bus != null && _hasUsableCoords(bus))
            Marker(
              markerId: MarkerId(bus.id),
              position: _positionOf(bus),
              infoWindow: InfoWindow(
                title: bus.plate,
                snippet: '${bus.route} · ${bus.available}/${bus.capacity} seats',
              ),
              // Live bus = YOUR bus picture - the same one the passenger sees.
              icon: _busIcon,
              // The picture points "up", so rotate it to the heading and lay it
              // flat on the map like a real vehicle.
              flat: true,
              rotation: _headingOf(bus),
            ),
          // ---------------- waiting passengers ----------------
          for (final p in _waiting)
            Marker(
              markerId: MarkerId('pax-${p.uid}'),
              position: LatLng(p.lat, p.lon),
              // Passenger picture; rose pin only as a fallback.
              icon: _passengerIcon ?? _fallbackPassengerIcon,
              // A person is not a vehicle: never flat, never rotated.
              flat: false,
              rotation: 0,
              infoWindow: InfoWindow(
                title: p.name,
                snippet: [
                  '${p.seats} seat${p.seats == 1 ? '' : 's'}',
                  if (p.fromBarangay.isNotEmpty) 'waiting at ${p.fromBarangay}',
                  if (bus != null && bus.hasLocation)
                    p.distanceLabelFrom(bus.lat, bus.lon),
                ].join(' · '),
                onTap: () => _selectPassenger(p),
              ),
            ),
        };

        return Stack(
          children: [
            // The GoogleMap is ALWAYS mounted, in every state.
            // Loading / empty / error are overlays drawn on top of it. Any
            // branch that returns a different widget here destroys the Android
            // platform view and builds a brand new one on the next frame -
            // that is what produced "Hosting view in platform view: 0 ... 53",
            // the 97-frame skips and the lost connection.
            GoogleMap(
              initialCameraPosition: CameraPosition(
                target: (bus != null && _hasUsableCoords(bus))
                    ? _positionOf(bus)
                    : _palawanFallback,
                zoom: 14,
              ),
              markers: markers,
              // Only turn the blue dot on when permission is really granted;
              // enabling it without permission is what prints
              // "Cannot enable MyLocation layer as location permissions are
              // not granted" on every single map creation.
              myLocationEnabled: _locationGranted,
              myLocationButtonEnabled: false,
              zoomControlsEnabled: false,
              compassEnabled: false,
              mapToolbarEnabled: false,
              onMapCreated: (c) {
                _mapController = c;
                if (!_mapReady) {
                  _mapReady = true;
                  // One rebuild to unlock the "centre on me" button. Guarded, so
                  // it cannot loop.
                  if (mounted) setState(() {});
                }
              },
              padding: const EdgeInsets.only(top: 100, bottom: 200),
            ),

            if (bus != null) ...[
              Positioned(
                top: 12,
                left: 12,
                right: 12,
                child: SafeArea(
                  bottom: false,
                  child: _StatusBar(
                    bus: bus,
                    waitingCount: _waiting.length,
                    onCenter: () => _centerOnBus(bus),
                  ),
                ),
              ),
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  top: false,
                  child: _selectedPing != null
                      ? _PassengerCard(
                          ping: _selectedPing!,
                          bus: bus,
                          onClose: _clearPassenger,
                          onPickedUp: () => _markPickedUp(_selectedPing!),
                          onCenter: () {
                            final c = _mapController;
                            if (c == null || !_mapReady) return;
                            try {
                              c.animateCamera(CameraUpdate.newLatLngZoom(
                                LatLng(_selectedPing!.lat, _selectedPing!.lon),
                                17,
                              ));
                            } catch (_) {}
                          },
                        )
                      : _DriverBusCard(bus: bus),
                ),
              ),
            ],

            if (loading)
              const _MapOverlay(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 12),
                    Text('Loading your bus…'),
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
            else if (bus == null)
              const _MapOverlay(
                child: EmptyState(
                  icon: Icons.route_outlined,
                  title: 'No Bus Assigned',
                  message: 'Contact admin to assign you a bus.',
                ),
              ),
          ],
        );
      },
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

class _StatusBar extends StatelessWidget {
  final BusModel bus;
  final int waitingCount;
  final VoidCallback onCenter;

  const _StatusBar({
    required this.bus,
    required this.onCenter,
    this.waitingCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    // ROUND 24: the crew never sees "signal weak" / "signal lost" either.
    // If their own uplink goes quiet the chip keeps the bus icon and reports
    // the last published speed and how long ago it went out.
    final isLive = bus.tripActive && !bus.isStale;
    final isQuiet = bus.tripActive && bus.isStale;

    final agoSeconds = bus.lastUpdated == null
        ? null
        : DateTime.now().difference(bus.lastUpdated!).inSeconds;
    final ago = agoSeconds == null
        ? null
        : (agoSeconds < 60 ? '${agoSeconds}s ago' : '${agoSeconds ~/ 60}m ago');
    final speed = bus.speed.round();

    final (color, icon, label) = isLive
        ? (AppColors.success, Icons.directions_bus, 'Trip active · $speed km/h')
        : isQuiet
            ? (
                AppColors.primary,
                Icons.directions_bus,
                'Last update ${ago ?? 'a while ago'} · $speed km/h'
              )
            : (AppColors.textSecondary, Icons.pause_circle, 'Trip inactive');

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
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                  ),
                ),
                Text(
                  bus.hasLocation
                      ? '${bus.lat.toStringAsFixed(4)}, ${bus.lon.toStringAsFixed(4)}'
                      : 'No GPS fix yet',
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 10,
                  ),
                ),
              ],
            ),
          ),
          if (waitingCount > 0) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFFE91E63).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person_pin_circle,
                      size: 16, color: Color(0xFFE91E63)),
                  const SizedBox(width: 4),
                  Text(
                    '$waitingCount waiting',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFE91E63),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],
          Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: onCenter,
              child: Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.my_location,
                    color: AppColors.primary, size: 20),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _DriverBusCard extends StatelessWidget {
  final BusModel bus;
  const _DriverBusCard({required this.bus});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(12),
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
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            bus.plate,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            bus.route,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 13,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _Stat(
                  icon: Icons.event_seat,
                  value: '${bus.available}/${bus.capacity}',
                  label: 'Seats',
                ),
              ),
              Expanded(
                child: _Stat(
                  icon: Icons.speed,
                  value: '${bus.speed.toStringAsFixed(0)} km/h',
                  label: 'Speed',
                ),
              ),
              Expanded(
                child: _Stat(
                  icon: Icons.place_outlined,
                  value: bus.nextStop,
                  label: 'Next Stop',
                ),
              ),
            ],
          ),
          if (bus.lastUpdated != null) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.access_time,
                    size: 12, color: AppColors.textSecondary),
                const SizedBox(width: 4),
                Text(
                  'Updated ${_formatAgo(bus.lastUpdated!)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  String _formatAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return '${diff.inSeconds}s ago';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    return '${diff.inHours}h ago';
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const _Stat({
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

/// The card that opens when the driver taps a waiting passenger's pin.
///
/// Shows exactly what he needs to plan the stop: who it is, how many seats,
/// where they are boarding, and how far they are from the bus right now.
class _PassengerCard extends StatelessWidget {
  final PassengerPing ping;
  final BusModel bus;
  final VoidCallback onClose;
  final VoidCallback onPickedUp;
  final VoidCallback onCenter;

  const _PassengerCard({
    required this.ping,
    required this.bus,
    required this.onClose,
    required this.onPickedUp,
    required this.onCenter,
  });

  static const Color _pink = Color(0xFFE91E63);

  @override
  Widget build(BuildContext context) {
    final distance = bus.hasLocation
        ? ping.distanceLabelFrom(bus.lat, bus.lon)
        : 'distance unknown';

    return Container(
      margin: const EdgeInsets.all(12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surfaceSolid,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: _pink.withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: _pink.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.person_pin_circle,
                    color: _pink, size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      ping.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      'Waiting passenger · $distance',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: onClose,
                icon: const Icon(Icons.close, size: 18),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _chip(Icons.event_seat,
                  '${ping.seats} seat${ping.seats == 1 ? '' : 's'}'),
              if (ping.fromBarangay.isNotEmpty)
                _chip(Icons.trip_origin, 'Board at ${ping.fromBarangay}'),
              if (ping.toBarangay.isNotEmpty)
                _chip(Icons.flag_outlined, 'To ${ping.toBarangay}'),
              if (ping.accuracy > 0)
                _chip(Icons.my_location, '±${ping.accuracy.round()} m GPS'),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onCenter,
                  icon: const Icon(Icons.center_focus_strong, size: 18),
                  label: const Text('Centre'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: onPickedUp,
                  icon: const Icon(Icons.check_circle_outline, size: 18),
                  label: const Text('Picked up'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.success,
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _chip(IconData icon, String label) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.surfaceLight,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: AppColors.textSecondary),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ],
        ),
      );
}
