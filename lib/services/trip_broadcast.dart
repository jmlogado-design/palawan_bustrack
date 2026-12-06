import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

import '../models/bus_model.dart';
import 'firestore_service.dart';
import 'location_service.dart';

/// What the crew's phone is doing right now, for on-screen proof.
class TripStatus {
  const TripStatus({
    this.live = false,
    this.busId,
    this.fixes = 0,
    this.publishes = 0,
    this.metres = 0,
    this.lastFixAt,
    this.lastPublishAt,
    this.wakeLock = true,
    this.error,
  });

  final bool live;
  final String? busId;

  /// GPS fixes received since Go Live.
  final int fixes;

  /// Positions actually written to Firestore since Go Live.
  final int publishes;

  /// Metres travelled since the last write.
  final double metres;
  final DateTime? lastFixAt;
  final DateTime? lastPublishAt;

  /// False once the phone has refused the wake lock and we fell back.
  final bool wakeLock;
  final String? error;

  TripStatus copyWith({
    bool? live,
    String? busId,
    int? fixes,
    int? publishes,
    double? metres,
    DateTime? lastFixAt,
    DateTime? lastPublishAt,
    bool? wakeLock,
    String? error,
  }) {
    return TripStatus(
      live: live ?? this.live,
      busId: busId ?? this.busId,
      fixes: fixes ?? this.fixes,
      publishes: publishes ?? this.publishes,
      metres: metres ?? this.metres,
      lastFixAt: lastFixAt ?? this.lastFixAt,
      lastPublishAt: lastPublishAt ?? this.lastPublishAt,
      wakeLock: wakeLock ?? this.wakeLock,
      error: error ?? this.error,
    );
  }
}

/// The app-wide owner of the live bus broadcast.
///
/// ROUND-17 - why this class exists:
/// `driver_home.dart` builds its body as `tabs[_index]`, not an IndexedStack, so
/// opening Bookings / Live Map DISPOSES MyBusTab. MyBusTab.dispose() called
/// LocationService.stopTrip(), which killed the GPS subscription and the write
/// loop. The bus then sat frozen on the passenger map until somebody pressed
/// "Go Live" again - exactly the bug reported: "single update only when Go Live
/// is clicked".
///
/// So the broadcast no longer belongs to a screen. It lives here for the whole
/// app session: start it once with the bus, and it keeps publishing every time
/// the phone moves [LocationService.publishDistanceMetres] or
/// [LocationService.publishInterval] passes, no matter which tab is open, and
/// whether or not a single widget is alive.
class TripBroadcast {
  TripBroadcast._();

  /// Listenable status for the crew UI (See "live" strip on My Bus).
  static final ValueNotifier<TripStatus> status =
      ValueNotifier<TripStatus>(const TripStatus());

  static LocationService? _loc;
  static String? _busId;
  static FirestoreService? _service;
  static double? _lastLat;
  static double? _lastLon;

  /// Set when the crew deliberately goes offline, so the auto-resume in
  /// MyBusTab cannot immediately switch the trip back on while Firebase is
  /// still catching up on the `tripActive: false` write.
  static DateTime? _suppressResumeUntil;

  /// Tests turn this off so a seeded "live" bus does not start a real broadcast
  /// in the middle of an unrelated layout test. In the app it stays true.
  static bool autoResumeEnabled = true;

  static bool get isLive => _busId != null;
  static String? get busId => _busId;

  /// True while the crew is allowed to be resumed automatically after the app
  /// was closed or the tab was rebuilt.
  static bool get mayAutoResume {
    if (!autoResumeEnabled) return false;
    final until = _suppressResumeUntil;
    if (until == null) return true;
    return DateTime.now().isAfter(until);
  }

  /// Start (or continue) the broadcast for [bus].
  ///
  /// Publishes the current position FIRST, then flips `tripActive`, then keeps
  /// writing as the phone moves. Calling it twice for the same bus is a no-op,
  /// so a rebuilding tab, a resumed app or a second tap cannot double the writes.
  static Future<void> start({
    required BusModel bus,
    required FirestoreService service,
    bool announce = true,
  }) async {
    if (_busId == bus.id && _loc?.isTracking == true) return;

    _busId = bus.id;
    _service = service;
    _loc = LocationService();
    // Every accepted fix (even one below the publish threshold) feeds the crew's
    // live strip, so "GPS 3 s ago" is honest.
    LocationService.onFix = noteFix;
    status.value = TripStatus(live: true, busId: bus.id);

    // ---- publish the REAL position first -------------------------------
    final seed = await _loc!.getCurrentPosition();
    if (seed != null) {
      await _write(seed);
    }

    await service.updateBus(bus.copyWith(
      tripActive: true,
      lastUpdated: DateTime.now(),
      lat: seed?.latitude,
      lon: seed?.longitude,
    ));

    _loc!.startTrip(
      pushImmediately: false,
      onUpdate: _write,
      onError: (e) => _fail(e),
    );

    // The seed above is already on the map. Note this must come AFTER
    // startTrip(), because startTrip() clears the previous anchor.
    if (seed != null) _loc!.seedPublished(seed);
  }

  static Future<void> _write(Position pos) async {
    final service = _service;
    final id = _busId;
    if (service == null || id == null) return;
    try {
      await service.updateBusLocation(
        id,
        pos.latitude,
        pos.longitude,
        heading: pos.heading,
        speed: pos.speed * 3.6, // m/s -> km/h, the unit the cards show
      );
      _lastLat = pos.latitude;
      _lastLon = pos.longitude;
      final s = status.value;
      status.value = s.copyWith(
        live: true,
        busId: id,
        publishes: s.publishes + 1,
        metres: 0,
        lastPublishAt: DateTime.now(),
        lastFixAt: DateTime.now(),
        wakeLock: true,
        error: null,
      );
    } catch (e) {
      _fail(e);
    }
  }

  /// Called for every accepted GPS fix (published or not) so the crew can see
  /// the phone is actually receiving GPS even between writes.
  static void noteFix(Position pos) {
    final last = _lastLat;
    final lastLon = _lastLon;
    final metres = (last == null || lastLon == null)
        ? 0.0
        : Geolocator.distanceBetween(
            last, lastLon, pos.latitude, pos.longitude);
    final s = status.value;
    status.value = s.copyWith(
      live: true,
      fixes: s.fixes + 1,
      metres: metres,
      lastFixAt: DateTime.now(),
    );
  }

  static void _fail(Object error) {
    final s = status.value;
    status.value = s.copyWith(live: s.live, error: error.toString());
    debugPrint('TripBroadcast: $error');
  }

  /// Go Offline, sign-out, or a bus that stopped being ours.
  static void stop() {
    LocationService.onFix = null;
    _loc?.stopTrip();
    _loc = null;
    _busId = null;
    _service = null;
    _lastLat = null;
    _lastLon = null;
    _suppressResumeUntil = DateTime.now().add(const Duration(seconds: 20));
    status.value = const TripStatus();
  }

  /// Used by AuthService.signOut via LocationService.stopAll(), and when a crew
  /// account opens a phone that was left broadcasting.
  static bool isLiveFor(String id) => _busId == id && isLive;

  /// Tests only: wipe everything, including the auto-resume suppression window.
  @visibleForTesting
  static void debugReset() {
    LocationService.onFix = null;
    _loc?.stopTrip();
    _loc = null;
    _busId = null;
    _service = null;
    _lastLat = null;
    _lastLon = null;
    _suppressResumeUntil = null;
    status.value = const TripStatus();
  }
}
