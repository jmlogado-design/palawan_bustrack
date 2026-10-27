import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';

/// Wraps geolocator for the driver's trip broadcast.
///
/// Round-5 changes (all about "my bus shows at Puerto Princesa"):
/// * [getCurrentPosition] now answers *fast* (short time limit) and falls back
///   to the last known fix, so pressing "Start Trip" can publish a real
///   position instead of waiting 15 s (or forever) for the first stream event.
/// * [startTrip] pushes the current position immediately unless told not to.
/// * The stream is created with an explicit first-emit guarantee: the last
///   known location is delivered as soon as the subscription starts.
class LocationService {
  /// Every instance that has ever been created, so a sign-out can stop the
  /// broadcast no matter which screen started it. On a shared test device the
  /// previous account's trip used to keep running after logout.
  static final List<LocationService> _instances = <LocationService>[];

  /// Stop broadcasting on EVERY LocationService in the app.
  static void stopAll() {
    for (final s in List<LocationService>.of(_instances)) {
      s.stopTrip();
    }
  }

  LocationService() {
    _instances.add(this);
  }

  StreamSubscription<Position>? _positionStream;
  bool _pushingFirst = false;

  /// A "last known" fix older than this is rejected: it is almost certainly
  /// from a previous session or a previous account, and publishing it is what
  /// makes several buses appear at one single point.
  static const Duration maxLastKnownAge = Duration(seconds: 90);

  /// Last coordinate we successfully published, used to drop duplicates.
  double? _lastLat;
  double? _lastLon;

  /// Request all location permissions (foreground + background).
  Future<bool> ensurePermission() async {
    final loc = await Permission.location.request();
    if (!loc.isGranted) return false;

    // Android 10+ often refuses "always" - foreground is enough for a live trip.
    final bg = await Permission.locationAlways.request();
    return bg.isGranted || loc.isGranted;
  }

  /// Best-effort current position. Returns null only if we truly have nothing.
  ///
  /// Order: quick high-accuracy read -> last known fix -> null.
  /// `timeLimit` stops this from hanging on a cold GPS start indoors.
  Future<Position?> getCurrentPosition({
    Duration timeLimit = const Duration(seconds: 12),
  }) async {
    final hasPermission = await ensurePermission();
    if (!hasPermission) return null;

    final serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) return null;

    try {
      final fresh = await Geolocator.getCurrentPosition(
        locationSettings: LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: timeLimit,
        ),
      );
      if (_isSane(fresh)) return fresh;
    } catch (_) {
      // Timed out / no fix yet: fall through to the cached position.
    }

    try {
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && _isSane(last) && _isFresh(last)) return last;
    } catch (_) {
      // Ignore: nothing cached.
    }

    return null;
  }

  /// Start broadcasting.
  ///
  /// [pushImmediately] (default true) sends the current position right away, so
  /// the bus appears where the driver actually is the moment the trip goes
  /// live - not at a placeholder in Puerto Princesa.
  void startTrip({
    required Future<void> Function(Position position) onUpdate,
    required void Function(Object error) onError,
    bool pushImmediately = true,
  }) {
    stopTrip();

    final locationSettings = AndroidSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
      intervalDuration: const Duration(seconds: 15),
      foregroundNotificationConfig: const ForegroundNotificationConfig(
        notificationTitle: 'Palawan BusTrack Active',
        notificationText: 'Broadcasting live location along South Highway',
        enableWakeLock: true,
      ),
    );

    _positionStream = Geolocator.getPositionStream(
      locationSettings: locationSettings,
    ).listen(
      (Position position) async {
        try {
          if (!_isSane(position)) return;
          if (!_movedEnough(position)) return;
          await onUpdate(position);
        } catch (e) {
          onError(e);
        }
      },
      onError: onError,
    );

    if (pushImmediately) {
      unawaited(_pushFirstFix(onUpdate, onError));
    }
  }

  /// One immediate publish at the start of a trip.
  Future<void> _pushFirstFix(
    Future<void> Function(Position position) onUpdate,
    void Function(Object error) onError,
  ) async {
    if (_pushingFirst) return;
    _pushingFirst = true;
    try {
      final pos = await getCurrentPosition();
      if (pos == null) return;
      if (!_movedEnough(pos)) return;
      await onUpdate(pos);
    } catch (e) {
      onError(e);
    } finally {
      _pushingFirst = false;
    }
  }

  /// A cached position from an older session belongs to a different account or
  /// a different place - never publish it as "where this bus is now".
  bool _isFresh(Position p) {
    final recorded = p.timestamp;
    if (recorded == null) return false; // unknown age -> do not trust it
    return DateTime.now().difference(recorded) <= maxLastKnownAge;
  }

  bool _isSane(Position p) {
    if (p.latitude.isNaN || p.longitude.isNaN) return false;
    if (p.latitude.abs() > 90 || p.longitude.abs() > 180) return false;
    if (p.latitude == 0 && p.longitude == 0) return false;
    return true;
  }

  /// Skip writes that would only burn Firestore quota, but always keep the
  /// very first one (so "Start Trip" is never silent).
  bool _movedEnough(Position p) {
    final wasNull = _lastLat == null || _lastLon == null;
    if (wasNull) {
      _lastLat = p.latitude;
      _lastLon = p.longitude;
      return true;
    }
    final metres = Geolocator.distanceBetween(
      _lastLat!,
      _lastLon!,
      p.latitude,
      p.longitude,
    );
    if (metres < 8) return false; // stayed put
    _lastLat = p.latitude;
    _lastLon = p.longitude;
    return true;
  }

  /// Stop the periodic broadcast.
  void stopTrip() {
    _positionStream?.cancel();
    _positionStream = null;
    _lastLat = null;
    _lastLon = null;
  }

  bool get isTracking => _positionStream != null;
}
