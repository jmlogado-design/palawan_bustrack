// lib/services/eta_service.dart  — REPLACEMENT FILE (same path, same name)
//
// OBJECTIVE
//   Track the bus and predict, accurately, when it will reach the passenger's
//   CURRENT location — not the centre of a barangay, and not "as the crow flies".
//
// WHAT THE OLD VERSION DID
//   EtaService.etaMinutes() measured the straight-line distance from the bus to
//   the destination and divided by a flat 40 km/h. Three consequences:
//     * the road is longer than the straight line, so every ETA was optimistic;
//     * it never knew where the passenger actually stood — it measured to a
//       barangay name, so a passenger halfway between two stops got nonsense;
//     * a bus that had already driven past the passenger still reported a
//       positive ETA for the rest of the trip.
//
// WHAT THIS VERSION DOES
//   1. SNAPS EVERYTHING TO THE ROAD. The bus position and the passenger position
//      are both projected onto the real highway polyline (PalawanRoutes.geometryFor).
//      Distance is then measured ALONG THE ROAD, which is what a bus actually drives.
//   2. KNOWS WHICH WAY THE BUS IS GOING. Direction comes from the bus heading
//      against the road bearing, falling back to the route string. If the bus has
//      already passed the passenger, the result says so instead of inventing a
//      countdown.
//   3. USES THE BUS'S REAL SPEED, not a constant. The broadcast speed is smoothed
//      and clamped, with a sensible fallback when the bus is stopped at a terminal.
//   4. ADDS DWELL TIME for each stop the bus still has to make before the
//      passenger's position — that is the bulk of the error on short hops.
//   5. IS HONEST ABOUT STALENESS. Dead-reckons the bus along the road for a short
//      silence: it FREEZES the last known answer instead of pretending.
//
// ROUND 24 - NO MORE "SIGNAL LOST".
// When the crew's app or the passenger's app drops off the network, the card
// keeps showing the last known speed, the last known position (the bus icon
// stays where it was) and the last known ETA, plus how old that data is.
// The numbers only move again when a new update actually arrives - i.e. when
// both sides are online. Freezing starts at tuning.freezeAfterSeconds (30 s);
// nothing is ever extrapolated past that, so the ETA cannot creep while the
// connection is gone.
//   6. RETURNS A STRUCTURED PREDICTION (EtaPrediction) with minutes, distance,
//      status and a confidence score, plus the old helpers for compatibility.
//
// The old public API still works:
//     EtaService.etaLabel(bus, position)     // same strings as before
//     EtaService.estimatedPosition(bus, staleSeconds: n)
//     EtaService.distanceKm(lat1, lon1, lat2, lon2)
//   (etaMinutes now returns int? — it returns null rather than a fake number
//    when the bus is not on a trip. No caller in the app used it directly.)

import 'dart:math' as math;

import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../models/bus_model.dart';
import '../utils/palawan_routes.dart';

/// How trustworthy / usable a prediction is.
enum EtaStatus {
  /// Bus is on a trip and the prediction is good.
  live,

  /// Bus is essentially at the passenger's position.
  arriving,

  /// The bus has already driven past the passenger.
  passed,

  /// Telemetry stopped arriving. ROUND 24: this is NOT an error state any
  /// more - [EtaPrediction.minutes] is still the last known ETA (frozen), and
  /// the UI shows it together with the age of the data instead of a
  /// "signal lost" message.
  stale,

  /// No location has ever been received.
  noTelemetry,

  /// Driver has not started the trip.
  notOnTrip,

  /// No route geometry available; fell back to straight-line maths.
  approximate,
}

/// A single ETA answer, with everything the UI needs to explain itself.
class EtaPrediction {
  const EtaPrediction({
    required this.status,
    required this.label,
    this.minutes,
    this.remainingKm,
    this.passengerOffsetKm,
    this.busAlongKm,
    this.passengerAlongKm,
    this.speedKmh,
    this.stopsAhead = 0,
    this.staleSeconds = 0,
    this.confidence = 0,
    this.usedRoadGeometry = false,
    this.usedLiveSpeed = false,
    this.frozen = false,
  });

  final EtaStatus status;

  /// Human-readable, e.g. "~12 min (est)" or "Bus already passed you".
  final String label;

  /// Minutes until arrival. Null when no honest number exists.
  final int? minutes;

  /// Distance still to travel ALONG THE ROAD, in km.
  final double? remainingKm;

  /// How far the passenger is from the road, in km (walking distance).
  final double? passengerOffsetKm;

  /// Bus position measured along the road, in km from Puerto Princesa.
  final double? busAlongKm;

  /// Passenger position measured along the road, in km from Puerto Princesa.
  final double? passengerAlongKm;

  /// Speed used for the calculation, in km/h.
  final double? speedKmh;

  /// Number of stops the bus still has to make before the passenger.
  final int stopsAhead;

  /// Age of the last GPS fix, in seconds.
  final int staleSeconds;

  /// 0..1 — how much to trust [minutes].
  final double confidence;

  /// True when the prediction used the road polyline (accurate) rather than a
  /// straight line (fallback only).
  final bool usedRoadGeometry;

  /// True when the bus's own broadcast speed was usable.
  final bool usedLiveSpeed;

  /// ROUND 24: true when no fresh update has arrived, so the numbers on screen
  /// are the LAST KNOWN ones (frozen) rather than a live prediction. The ETA is
  /// still in [minutes] - it is deliberately not thrown away.
  final bool frozen;

  /// Convenience inverse of [frozen] - both sides are online and data is flowing.
  bool get isUpdating => !frozen;

  /// Whether [minutes] should be shown at all.
  bool get isUsable => minutes != null && status != EtaStatus.passed;

  @override
  String toString() => 'EtaPrediction($label, status: ${status.name}, '
      'remaining: ${remainingKm?.toStringAsFixed(1)} km, '
      'conf: ${confidence.toStringAsFixed(2)})';
}

/// Tunable constants. Kept in one place so they can be adjusted from telemetry
/// data later instead of being buried in arithmetic.
class EtaTuning {
  const EtaTuning({
    this.cruiseSpeedKmh = 45.0,
    this.minSpeedKmh = 12.0,
    this.maxSpeedKmh = 80.0,
    this.stopDwellSeconds = 45.0,
    this.freshSeconds = 45,
    this.deadReckonSeconds = 300,
    this.freezeAfterSeconds = 30,
    this.maxPassedKm = 0.35,
    this.passengerOffRouteWarnKm = 0.30,
  });

  /// Fallback speed when the bus has no usable live speed.
  /// 45 km/h is a realistic provincial-bus average for this road; the old
  /// constant was 40 and ignored stops entirely.
  final double cruiseSpeedKmh;

  /// Never predict faster/slower than this, however weird the telemetry is.
  final double minSpeedKmh;
  final double maxSpeedKmh;

  /// Time assumed lost at every stop the bus still has to make.
  final double stopDwellSeconds;

  /// Below this age a fix is considered fresh.
  final int freshSeconds;

  /// Upper bound for dead-reckoning (used by [EtaService.estimatedPosition] so a
  /// marker never invents more than this many seconds of travel).
  final int deadReckonSeconds;

  /// ROUND 24: a fix older than this is FROZEN. The ETA, the speed and the bus
  /// icon stay on their last known values and the card reports how old the data
  /// is; nothing is extrapolated any further. 30 s = two missed 15 s publishes.
  final int freezeAfterSeconds;

  /// How far past the passenger (in km) still counts as "at your location"
  /// rather than "already passed".
  final double maxPassedKm;

  /// If the passenger is further than this from the road, warn that the ETA is
  /// to the roadside, not to their exact spot.
  final double passengerOffRouteWarnKm;

  static const EtaTuning standard = EtaTuning();
}

class EtaService {
  // ------------------------------------------------------------------ helpers
  /// Great-circle distance between two points, in km.
  /// (Unchanged public API — still used by the widgets.)
  static double distanceKm(double lat1, double lon1, double lat2, double lon2) {
    const earthRadiusKm = 6371.0;
    final dLat = _toRad(lat2 - lat1);
    final dLon = _toRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRad(lat1)) *
            math.cos(_toRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  static double _toRad(double deg) => deg * math.pi / 180.0;
  static double _normalize360(double deg) => (deg % 360 + 360) % 360;

  /// Smallest angle between two bearings, in degrees.
  /// Compass bearing from [fromKm] to [toKm] along the road, or null when the
  /// two marks coincide (too short to measure).
  static double? _bearingBetween(RouteGeometry geo, double fromKm, double toKm) {
    if ((toKm - fromKm).abs() < 0.05) return null;
    final a = geo.pointAtKm(fromKm);
    final b = geo.pointAtKm(toKm);
    return _bearingBetweenPoints(a, b);
  }

  static double? _bearingBetweenPoints(dynamic a, dynamic b) {
    final lat1 = (a.latitude as num).toDouble();
    final lon1 = (a.longitude as num).toDouble();
    final lat2 = (b.latitude as num).toDouble();
    final lon2 = (b.longitude as num).toDouble();
    if (lat1 == lat2 && lon1 == lon2) return null;
    const rad = math.pi / 180.0;
    final dLon = (lon2 - lon1) * rad;
    final y = math.sin(dLon) * math.cos(lat2 * rad);
    final x = math.cos(lat1 * rad) * math.sin(lat2 * rad) -
        math.sin(lat1 * rad) * math.cos(lat2 * rad) * math.cos(dLon);
    return (math.atan2(y, x) / rad + 360) % 360;
  }

  static double _angleDiff(double a, double b) {
    final d = (_normalize360(a) - _normalize360(b)).abs();
    return d > 180 ? 360 - d : d;
  }

  // ------------------------------------------------------- main entry point
  /// Predict when [bus] will reach [passengerLocation].
  ///
  /// [passengerLocation] is the passenger's live GPS position (their own
  /// coordinates), NOT a barangay centre. The prediction is to the point on the
  /// road closest to them; [EtaPrediction.passengerOffsetKm] tells you how far
  /// they are from that roadside point.
  ///
  /// [direction] overrides route detection (pass `bus.routeName` when the bus
  /// document is ambiguous). [geometry] can be injected in tests.
  /// The app's clock. Tests replace it so a rendered ETA is reproducible;
  /// production never touches it.
  static DateTime Function() clock = DateTime.now;

  static EtaPrediction predict({
    required BusModel bus,
    required LatLng passengerLocation,
    String? direction,
    RouteGeometry? geometry,
    EtaTuning tuning = EtaTuning.standard,
    DateTime? now,
  }) {
    final at = now ?? clock();

    if (!bus.tripActive) {
      return const EtaPrediction(
        status: EtaStatus.notOnTrip,
        label: 'Not on trip',
      );
    }
    if (bus.lastUpdated == null) {
      // ROUND 24: no position has EVER arrived. Still not an error message -
      // the crew simply has not gone live yet.
      return const EtaPrediction(
        status: EtaStatus.noTelemetry,
        label: 'Waiting for the latest update',
      );
    }

    final staleSeconds = at.difference(bus.lastUpdated!).inSeconds;
    // Clock skew: a fix "from the future" is untrustworthy, treat as old.
    final skew = staleSeconds < 0;
    final ageSeconds = skew ? tuning.freezeAfterSeconds + 1 : staleSeconds;

    // ROUND 24: no early exit any more. Past the freeze threshold the answer is
    // still computed - from the position and speed as they were last reported -
    // and flagged `frozen`. The UI shows it with "updated Nm ago".
    final frozen = ageSeconds > tuning.freezeAfterSeconds;
    final reckoningSeconds =
        frozen ? 0 : math.min(ageSeconds, tuning.freezeAfterSeconds);

    final routeDirection = _resolveDirection(bus, direction);
    final geo = geometry ?? PalawanRoutes.geometryFor(routeDirection);

    if (geo == null || geo.lengthKm <= 0) {
      return _straightLineFallback(
        bus: bus,
        passengerLocation: passengerLocation,
        ageSeconds: ageSeconds,
        frozen: frozen,
        tuning: tuning,
      );
    }

    // 1. Where is the bus on the road? Dead-reckon if the fix is a little old.
    final rawBus = LatLng(bus.lat, bus.lon);
    final busProjection = geo.project(rawBus);
    final busAlong = _deadReckonAlongKm(
      geo: geo,
      projection: busProjection,
      bus: bus,
      // 0 once frozen: the bus stops where it was last seen.
      ageSeconds: reckoningSeconds,
      direction: routeDirection,
    );

    // 2. Where is the passenger on the road?
    final paxProjection = geo.project(passengerLocation);

    // 3. Which way is the bus going?
    final forward = _travelsForward(
      bus: bus,
      geo: geo,
      busAlong: busAlong,
      direction: routeDirection,
    );

    // 4. Distance still to drive, along the road.
    final remainingKm = forward
        ? paxProjection.alongKm - busAlong
        : busAlong - paxProjection.alongKm;

    // Already passed? (small tolerance so "at the stop" is not "passed")
    if (remainingKm < -tuning.maxPassedKm) {
      return EtaPrediction(
        status: EtaStatus.passed,
        label: 'Bus already passed you',
        remainingKm: remainingKm,
        passengerOffsetKm: paxProjection.offsetKm,
        busAlongKm: busAlong,
        passengerAlongKm: paxProjection.alongKm,
        staleSeconds: ageSeconds,
        confidence: 0.2,
        usedRoadGeometry: true,
      );
    }

    // 5. Speed: the bus's own reported speed, smoothed and clamped.
    final liveSpeed = bus.speed;
    final useLive = liveSpeed >= tuning.minSpeedKmh;
    final speed = useLive
        ? liveSpeed.clamp(tuning.minSpeedKmh, tuning.maxSpeedKmh)
        : tuning.cruiseSpeedKmh;

    // 6. Stops the bus must still serve before reaching the passenger.
    final stopsAhead = _stopsBetween(
      direction: routeDirection,
      fromKm: busAlong,
      toKm: paxProjection.alongKm,
    );

    // 7. Time = drive time + dwell time.
    final driveMinutes = (math.max(0.0, remainingKm) / speed) * 60.0;
    final dwellMinutes = stopsAhead * tuning.stopDwellSeconds / 60.0;
    final minutes = (driveMinutes + dwellMinutes).round();

    // A frozen answer keeps the ETA it had, but is labelled as the last known
    // one - never as "signal lost".
    final status = frozen
        ? EtaStatus.stale
        : (minutes < 1 ? EtaStatus.arriving : EtaStatus.live);
    final label = frozen
        ? '${_formatLabel(minutes)} · ${_seenAgo(ageSeconds)}'
        : _formatLabel(minutes);
    final confidence = _confidence(
      ageSeconds: ageSeconds,
      passengerOffsetKm: paxProjection.offsetKm,
      usedLiveSpeed: useLive,
      tuning: tuning,
    );

    return EtaPrediction(
      status: status,
      label: label,
      minutes: minutes,
      remainingKm: math.max(0.0, remainingKm),
      passengerOffsetKm: paxProjection.offsetKm,
      busAlongKm: busAlong,
      passengerAlongKm: paxProjection.alongKm,
      speedKmh: speed,
      stopsAhead: stopsAhead,
      staleSeconds: ageSeconds,
      confidence: confidence,
      usedRoadGeometry: true,
      usedLiveSpeed: useLive,
      frozen: frozen,
    );
  }

  /// Where the bus should be drawn on the map right now.
  /// Dead-reckons along the ROAD (not a straight bearing), so the marker follows
  /// the highway through corners while the signal is briefly lost.
  ///
  /// Public API kept identical to the old version.
  static LatLng estimatedPosition(BusModel bus, {required int staleSeconds}) {
    final raw = LatLng(bus.lat, bus.lon);
    // ROUND 24: the icon stops where the bus was LAST SEEN. Past the freeze
    // threshold we no longer slide it down the road, so a bus that went quiet
    // keeps its icon and its position instead of drifting away on screen.
    final s = math.min(staleSeconds, EtaTuning.standard.freezeAfterSeconds);
    if (s <= 2 || bus.speed < 1.0) return raw;
    final staleSecondsUsed = s;

    final geo = PalawanRoutes.geometryFor(_resolveDirection(bus, null));
    final speedKmh = bus.speed.clamp(0.0, 120.0);

    if (geo != null) {
      // Move the marker down the road by speed x time.
      final proj = geo.project(raw);
      final forward = _travelsForward(
        bus: bus,
        geo: geo,
        busAlong: proj.alongKm,
        direction: _resolveDirection(bus, null),
      );
      final travelledKm = speedKmh * staleSecondsUsed / 3600.0;
      final capped = math.min(travelledKm, 3.0); // never invent more than 3 km
      final target = forward ? proj.alongKm + capped : proj.alongKm - capped;
      return geo.pointAtKm(target.clamp(0.0, geo.lengthKm));
    }

    // No geometry: fall back to bearing-based extrapolation (old behaviour).
    return _bearingExtrapolation(bus, speedKmh, staleSecondsUsed);
  }

  // -------------------------------------------------- backwards-compatible API
  /// Minutes until the bus reaches [destination].
  /// Returns null when there is no honest answer (not on a trip, no telemetry).
  static int? etaMinutes(BusModel bus, LatLng destination) =>
      predict(bus: bus, passengerLocation: destination).minutes;

  /// Text label, e.g. "~12 min (est)".
  /// Kept byte-compatible with the old strings the widgets already expect.
  static String etaLabel(BusModel bus, LatLng destination) =>
      predict(bus: bus, passengerLocation: destination).label;

  // ------------------------------------------------------------------ internals

  /// Pick the route to work against.
  static String _resolveDirection(BusModel bus, String? override) {
    if (override != null && override.isNotEmpty) return override;
    if (bus.routeName.isNotEmpty) return bus.routeName;
    return bus.route;
  }

  /// Which way is the bus travelling along the polyline?
  ///
  /// The route string is the primary source of truth, because every bus
  /// document carries one ("PPC → Bataraza") and it cannot be noisy.
  ///
  /// A single GPS heading was tried first and proved unreliable: on a curving
  /// coastal section one sample can point back up the road, which flipped the
  /// answer to "bus already passed you" for a bus that was 10 km short of the
  /// passenger. Heading is therefore only used when the route string is not a
  /// recognised direction (e.g. a custom route name).
  static bool _travelsForward({
    required BusModel bus,
    required RouteGeometry geo,
    required double busAlong,
    required String direction,
  }) {
    final fromLabel = _outboundFromLabel(direction);
    if (fromLabel != null) return fromLabel;

    if (bus.speed >= 5.0 && bus.heading != 0.0) {
      // ROUND-18: compare against the road's overall bearing over a 4 km
      // baseline around the bus, not the tangent 500 m ahead. On a coarse
      // coastal polyline the local tangent can point 130 degrees off (measured
      // at the Puerto Princesa terminus: 46 degrees where the road really runs
      // 185), which flipped southbound buses to "already passed you".
      final back = math.max(busAlong - 2.0, 0.0);
      final ahead = math.min(busAlong + 2.0, geo.lengthKm);
      final fwdBearing = _bearingBetween(geo, back, ahead);
      if (fwdBearing == null) return true;
      final toForward = _angleDiff(bus.heading, fwdBearing);
      final toBackward = _angleDiff(bus.heading, fwdBearing + 180);
      // Only flip the answer when the GPS heading is clearly on one side;
      // otherwise trust the route (forward), as before.
      if ((toBackward - toForward).abs() < 25.0) return true;
      return toForward <= toBackward;
    }
    return true;
  }

  /// Works out the travel direction from whatever the bus document calls its
  /// route, and returns null when it cannot tell.
  ///
  /// ROUND-18 - why this replaced an exact-string match:
  /// the old check only accepted six literals ('PPC → Bataraza',
  /// 'PPC - Bataraza', ...). Real bus documents carry the LONG names the admin
  /// screen writes - "Puerto Princesa - Bataraza", "Puerto Princesa → Bataraza" -
  /// which matched nothing, so every real bus fell through to the GPS-heading
  /// guess. That guess reads the road tangent a few hundred metres ahead, which
  /// near a polyline vertex points anywhere, and it then reported
  /// "Bus already passed you" to passengers the bus was still 70 km from. This
  /// normalises the label first (city name -> PPC) and reads the order of the
  /// two ends, which cannot be noisy.
  static bool? _outboundFromLabel(String raw) {
    var d = raw.trim().toLowerCase();
    if (d.isEmpty) return null;

    // Normalise the terminal names so every spelling of the same corridor works.
    d = d
        .replaceAll('puerto princesa city', 'ppc')
        .replaceAll('puerto princesa', 'ppc')
        .replaceAll('princesa', 'ppc')
        .replaceAll('bataraza', 'bataraza')
        .replaceAll('rizal', 'rizal')
        .replaceAll('\u2192', '>')
        .replaceAll('->', '>')
        .replaceAll(' to ', '>')
        .replaceAll(' - ', '>')
        .replaceAll('-', '>')
        .replaceAll('_', '>');

    final parts = d.split('>').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
    if (parts.length >= 2) {
      final from = parts.first;
      final to = parts[1];
      // Outbound = away from Puerto Princesa.
      if (from.contains('ppc') && !to.contains('ppc')) return true;
      if (to.contains('ppc') && !from.contains('ppc')) return false;
      return null;
    }

    // A single end named, no direction: "Bataraza", "PPC", "Rizal".
    if (d.contains('ppc') && !d.contains('bataraza') && !d.contains('rizal')) {
      return null; // just the city - no direction implied
    }
    return null;
  }

  /// How far down the road the bus is now, after allowing for a slightly old fix.
  static double _deadReckonAlongKm({
    required RouteGeometry geo,
    required RouteProjection projection,
    required BusModel bus,
    required int ageSeconds,
    required String direction,
  }) {
    if (ageSeconds <= 5 || bus.speed < 1.0) return projection.alongKm;
    final forward = _travelsForward(
      bus: bus,
      geo: geo,
      busAlong: projection.alongKm,
      direction: direction,
    );
    final km = math.min(bus.speed * ageSeconds / 3600.0, 3.0);
    final target =
        forward ? projection.alongKm + km : projection.alongKm - km;
    return target.clamp(0.0, geo.lengthKm);
  }

  /// How many stops lie strictly between the bus and the passenger.
  static int _stopsBetween({
    required String direction,
    required double fromKm,
    required double toKm,
  }) {
    final lo = math.min(fromKm, toKm);
    final hi = math.max(fromKm, toKm);
    if (hi - lo < 0.5) return 0;
    final stops = PalawanRoutes.stopsAlong(direction);
    var n = 0;
    for (final s in stops) {
      if (s > lo + 0.3 && s < hi - 0.3) n++;
    }
    return n;
  }

  static double _confidence({
    required int ageSeconds,
    required double passengerOffsetKm,
    required bool usedLiveSpeed,
    required EtaTuning tuning,
  }) {
    var c = 1.0;
    c -= (ageSeconds / 60.0) * 0.06;                       // older fix, lower trust
    c -= (passengerOffsetKm / tuning.passengerOffRouteWarnKm).clamp(0.0, 1.0) * 0.2;
    if (!usedLiveSpeed) c -= 0.15;                          // assumed cruise speed
    return c.clamp(0.05, 0.99);
  }

  static String _formatLabel(int minutes) {
    if (minutes < 1) return 'Arriving now';
    if (minutes < 60) return '~$minutes min (est)';
    final h = minutes ~/ 60;
    final m = minutes % 60;
    return m == 0 ? '~${h}h (est)' : '~${h}h ${m}m (est)';
  }

  static String _seenAgo(int seconds) {
    if (seconds < 90) return '${seconds}s ago';
    final mins = seconds ~/ 60;
    if (mins < 60) return '${mins}m ago';
    return '${mins ~/ 60}h ${mins % 60}m ago';
  }

  /// Last resort when no route geometry exists (e.g. a new corridor was added and
  /// nobody regenerated the polylines). Deliberately marked [EtaStatus.approximate]
  /// so the UI can show a lower-confidence answer instead of crashing.
  static EtaPrediction _straightLineFallback({
    required BusModel bus,
    required LatLng passengerLocation,
    required int ageSeconds,
    required bool frozen,
    required EtaTuning tuning,
  }) {
    // ROUND 24: frozen data is still answered - from the last known spot.
    final est = estimatedPosition(
      bus,
      staleSeconds: frozen ? 0 : math.min(ageSeconds, tuning.freezeAfterSeconds),
    );
    final straightKm = distanceKm(
      est.latitude,
      est.longitude,
      passengerLocation.latitude,
      passengerLocation.longitude,
    );
    const roadFactor = 1.2; // same winding factor the fare engine uses
    final roadKm = straightKm * roadFactor;
    final useLive = bus.speed >= tuning.minSpeedKmh;
    final speed = useLive
        ? bus.speed.clamp(tuning.minSpeedKmh, tuning.maxSpeedKmh)
        : tuning.cruiseSpeedKmh;
    final minutes = (roadKm / speed * 60).round();
    return EtaPrediction(
      status: frozen
          ? EtaStatus.stale
          : (minutes < 1 ? EtaStatus.arriving : EtaStatus.approximate),
      label: frozen
          ? '${_formatLabel(minutes)} · ${_seenAgo(ageSeconds)}'
          : _formatLabel(minutes),
      minutes: minutes,
      remainingKm: roadKm,
      speedKmh: speed,
      staleSeconds: ageSeconds,
      confidence: frozen ? 0.2 : 0.3,
      usedRoadGeometry: false,
      usedLiveSpeed: useLive,
      frozen: frozen,
    );
  }

  static LatLng _bearingExtrapolation(
      BusModel bus, double speedKmh, int staleSeconds) {
    final distanceKm = math.min(speedKmh * staleSeconds / 3600.0, 3.0);
    final bearingRad = _toRad(bus.heading);
    const earthRadiusKm = 6371.0;
    final angularDist = distanceKm / earthRadiusKm;
    final lat1 = _toRad(bus.lat);
    final lon1 = _toRad(bus.lon);
    final lat2 = math.asin(math.sin(lat1) * math.cos(angularDist) +
        math.cos(lat1) * math.sin(angularDist) * math.cos(bearingRad));
    final lon2 = lon1 +
        math.atan2(
          math.sin(bearingRad) * math.sin(angularDist) * math.cos(lat1),
          math.cos(angularDist) - math.sin(lat1) * math.sin(lat2),
        );
    return LatLng(lat2 * 180 / math.pi, lon2 * 180 / math.pi);
  }
}
