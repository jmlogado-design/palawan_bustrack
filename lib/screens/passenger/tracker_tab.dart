import 'package:flutter/material.dart';

import '../../assets/bus_icon_png.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../../models/bus_model.dart';
import '../../services/eta_service.dart';
import '../../services/firestore_service.dart';
import '../../services/offline_cache.dart';
import '../../utils/constants.dart';
import '../../widgets/eta_card.dart';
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

  // Built-in markers only — nothing is loaded from assets, so this tab cannot
  // hit the "Unable to load asset" crash.
  /// The bus picture, built once from the bytes embedded in
  /// lib/assets/bus_icon_png.dart (no pubspec entry needed).
  static final BitmapDescriptor? _busIcon = buildBusMarkerIcon();

  static final BitmapDescriptor _liveBusIcon =
      BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
  static final BitmapDescriptor _staleBusIcon =
      BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
  static final BitmapDescriptor _myIcon =
      BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);

  @override
  void initState() {
    super.initState();
    _preloadCachedBuses();
    _getCurrentLocation();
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
        final liveCount = buses.where((b) => b.tripActive && !b.isStale).length;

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
              snippet: '${b.route} · ${b.available}/${b.capacity} seats',
              onTap: () => setState(() => _selectedBus = b),
            ),
            // Live bus = your bus picture; stale bus keeps the orange marker.
            icon: b.isStale ? _staleBusIcon : (_busIcon ?? _liveBusIcon),
            flat: !b.isStale && _busIcon != null,
            rotation: !b.isStale && _busIcon != null ? b.heading : 0,
          ));
        }

        // Passenger location marker
        if (_myLocation != null) {
          markers.add(Marker(
            markerId: const MarkerId('my_location'),
            position: _myLocation!,
            infoWindow: const InfoWindow(title: 'You are here'),
            icon: _myIcon,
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
        color: AppColors.surface,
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
        color: AppColors.surface,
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

            // The arrival prediction for the passenger's CURRENT location.
            // destination == _myLocation (or the Palawan centre until the GPS
            // fix arrives, in which case the card says so honestly).
            EtaCard(bus: bus, destination: destination),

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
                color: AppColors.surface,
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
