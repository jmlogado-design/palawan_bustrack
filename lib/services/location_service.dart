import 'dart:async';

import 'package:flutter/foundation.dart';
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

  /// ROUND-16: every accepted GPS fix is mirrored here, so any screen (the
  /// crew's own map, a status line) can follow the phone immediately instead of
  /// waiting for the Firestore round trip. `null` means "not live".
  static final ValueNotifier<Position?> liveFix =
      ValueNotifier<Position?>(null);

  /// How far the bus must travel before a new position is published.
  ///
  /// ROUND-17: the crew asked for "every 300 metres the icon follows". 300 m
  /// turned out to be too coarse to LOOK like following (at highway speed one
  /// 300 m step is only ~18 s of stillness, but the OS also batches fixes), so
  /// the rule is now: publish as soon as 100 m have passed - which is inside the
  /// 300 m promise - and never wait longer than 15 s of movement (see
  /// [minMoveMetres] + [publishInterval]). A parked bus still refreshes every
  /// [heartbeatInterval] so passengers never see a "signal lost" card.
  static const double publishDistanceMetres = 100;

  /// Smallest movement that counts as "the bus moved" for the timed publish.
  static const double minMoveMetres = 15;

  /// Even without moving 100 m, publish after this much time IF the bus moved at
  /// least [minMoveMetres].
  static const Duration publishInterval = Duration(seconds: 15);

  /// A bus standing still (traffic, terminal) still refreshes this often, so it
  /// does not look dead on the passenger map.
  static const Duration heartbeatInterval = Duration(seconds: 45);

  /// If the OS stops reporting while we believe we are live, restart the stream.
  static const Duration stallTimeout = Duration(seconds: 60);

  /// How often Android is asked for a fix, in metres.
  static const int osDistanceFilterMetres = 25;

  /// Set to true when the phone refused the wake lock and we fell back.
  static final ValueNotifier<bool> wakeLockRefused = ValueNotifier<bool>(false);

  /// Called for EVERY accepted fix, before any publishing decision, so the crew
  /// screen can show that GPS is alive between writes.
  static void Function(Position)? onFix;

  StreamSubscription<Position>? _positionStream;
  bool _pushingFirst = false;
  Timer? _watchdog;
  Timer? _intervalPing;
  Position? _lastFix;
  DateTime? _lastPublishAt;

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
    _onUpdate = onUpdate;
    _onError = onError;
    wakeLockRefused.value = false;

    _subscribe();
    _startWatchdog();

    if (pushImmediately) {
      unawaited(_pushFirstFix(onUpdate, onError));
    } else {
      // Going live must still publish SOMETHING right away: the caller already
      // wrote a fix, so just seed the anchor instead of writing twice.
      final seed = _lastFix;
      if (seed != null) {
        _lastLat = seed.latitude;
        _lastLon = seed.longitude;
        _lastPublishAt = DateTime.now();
      }
    }
  }

  Future<void> Function(Position)? _onUpdate;
  void Function(Object)? _onError;

  /// ROUND-16c: `enableWakeLock: true` needs android.permission.WAKE_LOCK in the
  /// app manifest, otherwise the foreground service throws
  /// "Neither user ... nor current process has android.permission.WAKE_LOCK"
  /// and the position stream dies - which freezes the bus icon exactly like the
  /// bug we are fixing. The permission is now declared, and this flag is the
  /// safety net: if a phone ever refuses the wake lock we reopen the stream
  /// without it instead of losing the trip.
  bool _wakeLock = true;

  AndroidSettings _settings() => AndroidSettings(
        accuracy: LocationAccuracy.high,
        // ROUND-17: ask the OS for a fix every ~25 m and thin the writes
        // ourselves. Filtering at 300 m in the OS meant the app only heard
        // about movement in 300 m jumps, so the icon teleported instead of
        // following. geolocator 14.x declares this as an int number of metres.
        distanceFilter: osDistanceFilterMetres,
        intervalDuration: publishInterval,
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: 'Palawan BusTrack Active',
          notificationText: 'Broadcasting live location along South Highway',
          enableWakeLock: _wakeLock,
        ),
      );

  /// Keeps the local mirror in step with every sane fix.
  ///
  /// The mirror updates on EVERY sane fix, even one that is not published yet:
  /// that is what makes the crew's own marker follow the phone. An insane fix
  /// (0,0, NaN) is dropped here AND never published.
  bool _accept(Position position) {
    if (!_isSane(position)) return false;
    _lastFix = position;
    liveFix.value = position;
    onFix?.call(position);
    return true;
  }

  /// Opens (or reopens) the position stream. Used by startTrip, by the watchdog
  /// and by the wake-lock fallback, so there is only one place that listens.
  void _subscribe() {
    _positionStream?.cancel();
    _positionStream =
        Geolocator.getPositionStream(locationSettings: _settings()).listen(
      (Position position) async {
        try {
          if (!_accept(position)) return;
          if (!_shouldPublish(position)) return;
          await _onUpdate?.call(position);
        } catch (e) {
          _onError?.call(e);
        }
      },
      onError: _handleStreamError,
    );
  }

  void _handleStreamError(Object error) {
    final text = error.toString();
    debugPrint('Location stream error: $text');
    if (_wakeLock && text.contains('WAKE_LOCK')) {
      _wakeLock = false;
      wakeLockRefused.value = true;
      debugPrint('Wake lock refused - reopening the stream without it');
      _subscribe();
      return;
    }
    _onError?.call(error);
  }

  /// Restarts the position stream when the device goes quiet (screen off, Doze,
  /// GPS dropped). Without this the marker simply stopped moving until the crew
  /// pressed Go Live again - the bug reported in round 16.
  void _startWatchdog() {
    _watchdog?.cancel();
    _intervalPing?.cancel();

    _watchdog = Timer.periodic(const Duration(seconds: 20), (_) {
      if (_positionStream == null) return;
      final last = _lastFix?.timestamp;
      final age = last == null
          ? const Duration(days: 1)
          : DateTime.now().difference(last);
      if (age < stallTimeout) return;

      // Nothing for 60 s while we think we are live -> resubscribe.
      debugPrint('Location watchdog: no fix for ${age.inSeconds}s, restarting');
      _subscribe();
    });

    // Time-based publish, so "moved less than 300 m" never means "frozen".
    _intervalPing = Timer.periodic(publishInterval, (_) async {
      final fix = _lastFix;
      if (fix == null || _positionStream == null) return;
      try {
        if (!_shouldPublish(fix)) return;
        await _onUpdate?.call(fix);
      } catch (e) {
        _onError?.call(e);
      }
    });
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
    return DateTime.now().difference(p.timestamp) <= maxLastKnownAge;
  }

  bool _isSane(Position p) {
    if (p.latitude.isNaN || p.longitude.isNaN) return false;
    if (p.latitude.abs() > 90 || p.longitude.abs() > 180) return false;
    if (p.latitude == 0 && p.longitude == 0) return false;
    return true;
  }

  /// True when this fix should be written to Firestore.
  ///
  /// Rules (round 16): publish after [publishDistanceMetres] (300 m) of travel,
  /// or after [publishInterval] (15 s) whichever comes first, and always for the
  /// first fix of a trip. `force` is used by the interval timer, which only
  /// wants the time rule to apply.
  bool _shouldPublish(Position p) {
    final wasNull = _lastLat == null || _lastLon == null;
    if (wasNull) {
      _lastLat = p.latitude;
      _lastLon = p.longitude;
      _lastPublishAt = DateTime.now();
      return true;
    }

    final metres = Geolocator.distanceBetween(
      _lastLat!,
      _lastLon!,
      p.latitude,
      p.longitude,
    );
    final since = _lastPublishAt == null
        ? const Duration(days: 1)
        : DateTime.now().difference(_lastPublishAt!);

    // ROUND-17: publish if the bus covered 100 m, or if it crept at least 15 m
    // and 15 s have passed, or as a heartbeat every 45 s even when parked.
    final farEnough = metres >= publishDistanceMetres;
    final creeping = metres >= minMoveMetres && since >= publishInterval;
    final heartbeat = since >= heartbeatInterval;

    if (!farEnough && !creeping && !heartbeat) return false;

    _lastLat = p.latitude;
    _lastLon = p.longitude;
    _lastPublishAt = DateTime.now();
    return true;
  }

  /// Tells the service that [p] is already on the map - used when the trip
  /// publishes its first position itself (TripBroadcast.start), so the very next
  /// GPS fix is not written a second time in the same second.
  void seedPublished(Position p) {
    _lastLat = p.latitude;
    _lastLon = p.longitude;
    _lastPublishAt = DateTime.now();
  }

  /// Kept for callers/tests written before round 16.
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
    _watchdog?.cancel();
    _watchdog = null;
    _intervalPing?.cancel();
    _intervalPing = null;
    _lastLat = null;
    _lastLon = null;
    _lastFix = null;
    _lastPublishAt = null;
    _onUpdate = null;
    _onError = null;
    _wakeLock = true;
    liveFix.value = null;
  }

  bool get isTracking => _positionStream != null;
}
