import 'bus_type.dart';
import 'seat_map.dart';
import '../utils/pbc1_codec.dart';

class BusModel {
  final String id;
  final String plate;
  final String route;
  final String routeName;
  final double lat;
  final double lon;

  /// Whether this document actually carries a GPS fix.
  ///
  /// The bus document only gets `lat`/`lon` once the driver's phone reports a
  /// position (`updateBusLocation`). A brand-new bus, a bus whose driver never
  /// pressed "Start Trip", or a bus whose driver denied location permission has
  /// NO fix - and until now `fromMap` silently substituted the Puerto Princesa
  /// city centre for it, which is why every driver appeared parked at PPC.
  final bool hasFix;
  final double speed;
  final double heading;
  final int capacity;
  final int available;
  final String driverUsername;

  /// Firebase uid of the driver this bus is assigned to.
  ///
  /// The username is only a display label - two personnel accounts can easily
  /// share or mistype one. Matching on the uid is what guarantees that "sign in
  /// as driver #4 on this phone" writes to bus #4 and nothing else.
  final String driverUid;
  final bool full;
  final String nextStop;
  final bool tripActive;
  final DateTime? lastUpdated;
  final BusType busType;
  final double baseFare;
  final double terminalFee;
  final SeatMap seatMap;

  /// [lat] and [lon] are NULLABLE on purpose. Passing real coordinates means the
  /// bus has a GPS fix; passing nothing means "no fix yet" and the bus is never
  /// drawn on a map (it used to be drawn at Puerto Princesa instead).
  BusModel({
    required this.id,
    required this.plate,
    required this.route,
    this.routeName = '',
    double? lat,
    double? lon,
    bool? hasFix,
    this.speed = 0.0,
    this.heading = 0.0,
    this.capacity = 60,
    this.available = 60,
    this.driverUsername = '',
    this.driverUid = '',
    this.full = false,
    this.nextStop = 'Terminal',
    this.tripActive = false,
    this.lastUpdated,
    this.busType = BusType.ordinary,
    this.baseFare = 20.0,
    this.terminalFee = 50.0,
    SeatMap? seatMap,
  })  : lat = lat ?? legacyDefaultLat,
        lon = lon ?? legacyDefaultLon,
        hasFix = hasFix ?? (lat != null && lon != null),
        seatMap = seatMap ?? SeatMap.empty();

  Map<String, dynamic> toMap() => {
    'id': id,
    'plate': plate,
    'route': route,
    'routeName': routeName,
    // Never write a made-up position: a document without lat/lon is honestly
    // "no GPS yet" instead of pretending to be in Puerto Princesa.
    if (hasFix) ...{
      'lat': lat,
      'lon': lon,
      // Proof that these numbers came from a real GPS write (see fromMap).
      'posSource': 'gps',
    },
    'speed': speed,
    'heading': heading,
    'capacity': capacity,
    'available': available,
    'driverUsername': driverUsername,
    'driverUid': driverUid,
    'full': full,
    'nextStop': nextStop,
    'tripActive': tripActive,
    'lastUpdated': lastUpdated?.toIso8601String(),
    'busType': busType.name,
    'baseFare': baseFare,
    'terminalFee': terminalFee,
    'seatMap': seatMap.toMap(),
  };

  factory BusModel.fromMap(Map<String, dynamic> m) {
    final type = busTypeFromString(m['busType']);
    return BusModel(
      id: m['id'] ?? '',
      plate: m['plate'] ?? '',
      route: m['route'] ?? '',
      routeName: m['routeName'] ?? '',
      lat: _tryDecodeToken(m)?.lat ?? (m['lat'] as num?)?.toDouble() ?? 9.7392,
      lon: _tryDecodeToken(m)?.lon ?? (m['lon'] as num?)?.toDouble() ?? 118.7353,
      hasFix: _detectFix(m),
      speed: (_tryDecodeToken(m)?.speed ?? (m['speed'] ?? 0)).toDouble(),
      heading: (_tryDecodeToken(m)?.heading ?? (m['heading'] ?? 0)).toDouble(),
      capacity: m['capacity'] ?? type.totalSeats,
      available: m['available'] ?? type.totalSeats,
      driverUsername: m['driverUsername'] ?? '',
      driverUid: m['driverUid'] ?? '',
      full: m['full'] ?? false,
      nextStop: m['nextStop'] ?? 'Terminal',
      tripActive: m['tripActive'] ?? false,
      lastUpdated: m['lastUpdated'] != null
          ? DateTime.tryParse(m['lastUpdated'])
          : null,
      busType: type,
      baseFare: (m['baseFare'] ?? type.baseFare).toDouble(),
      terminalFee: (m['terminalFee'] ?? type.terminalFee).toDouble(),
      seatMap: SeatMap.fromMap(m['seatMap'] as Map<String, dynamic>?),
    );
  }

  BusModel copyWith({
    int? available,
    bool? full,
    String? nextStop,
    double? lat,
    double? lon,
    bool? hasFix,
    double? speed,
    double? heading,
    String? driverUsername,
    String? driverUid,
    bool? tripActive,
    DateTime? lastUpdated,
    BusType? busType,
    double? baseFare,
    double? terminalFee,
    SeatMap? seatMap,
    String? route,
    String? routeName,
  }) =>
      BusModel(
        id: id,
        plate: plate,
        route: route ?? this.route,
        routeName: routeName ?? this.routeName,
        lat: lat ?? this.lat,
        lon: lon ?? this.lon,
        // Passing a real coordinate means we now have a fix.
        hasFix: hasFix ?? ((lat != null && lon != null) ? true : this.hasFix),
        speed: speed ?? this.speed,
        heading: heading ?? this.heading,
        capacity: capacity,
        available: available ?? this.available,
        driverUsername: driverUsername ?? this.driverUsername,
        driverUid: driverUid ?? this.driverUid,
        full: full ?? this.full,
        nextStop: nextStop ?? this.nextStop,
        tripActive: tripActive ?? this.tripActive,
        lastUpdated: lastUpdated ?? this.lastUpdated,
        busType: busType ?? this.busType,
        baseFare: baseFare ?? this.baseFare,
        terminalFee: terminalFee ?? this.terminalFee,
        seatMap: seatMap ?? this.seatMap,
      );

  /// The Puerto Princesa city-centre pair that old versions of this app wrote
  /// into EVERY bus document as a placeholder.
  static const double legacyDefaultLat = 9.7392;
  static const double legacyDefaultLon = 118.7353;

  /// A document counts as having a GPS fix when it carries real coordinates.
  ///
  /// Older builds always wrote `lat/lon`, filling in Puerto Princesa when they
  /// had nothing better - so many of your existing bus documents literally
  /// contain 9.7392 / 118.7353. Those are placeholders, not buses. New writes
  /// stamp `posSource: 'gps'`, which lets us tell the two apart: a document is
  /// trusted if it has the stamp, or if its coordinates are anything other
  /// than the placeholder pair.
  static bool _detectFix(Map<String, dynamic> m) {
    // A PBC-1 token is only ever written for a fix that passed the publish
    // gate, so it is itself proof of a real position. Without this line a
    // token-only document is judged to have no fix and the bus is not drawn
    // on any map.
    final token = m['p'];
    if (token is String && _looksLikePbc1(token)) return true;

    final rawLat = m['lat'];
    final rawLon = m['lon'];
    if (rawLat is! num || rawLon is! num) return false;
    final lat = rawLat.toDouble();
    final lon = rawLon.toDouble();
    if (lat == 0 && lon == 0) return false;
    if (lat.abs() > 90 || lon.abs() > 180) return false;
    if (m['posSource'] == 'gps') return true;
    return !(lat == legacyDefaultLat && lon == legacyDefaultLon);
  }

  /// Does this bus belong to the given account? uid first, username second.
  bool isDrivenBy({required String uid, required String username}) {
    if (driverUid.trim().isNotEmpty && uid.trim().isNotEmpty) {
      return driverUid.trim() == uid.trim();
    }
    return driverUsername.trim().isNotEmpty &&
        driverUsername.trim() == username.trim();
  }

  /// Cheap structural check so a corrupt `p` cannot claim a fix.
  static bool _looksLikePbc1(String token) => token.length == 11;

  /// Decode the token if present; null when absent or malformed.
  static Pbc1Fix? _tryDecodeToken(Map<String, dynamic> m) {
    final raw = m['p'];
    if (raw is! String || raw.isEmpty) return null;
    try {
      return Pbc1Codec.decode(raw);
    } on FormatException {
      // A corrupt token must never blank a bus that still has lat/lon.
      return null;
    }
  }

  /// True only when the bus has a fix AND the numbers are physically valid.
  /// Screens must use THIS before plotting a marker or computing an ETA.
  bool get hasLocation {
    if (!hasFix) return false;
    if (lat.abs() > 90 || lon.abs() > 180) return false;
    if (lat == 0 && lon == 0) return false; // null-island / empty write
    return true;
  }

  bool get isStale {
    if (lastUpdated == null) return true;
    return DateTime.now().difference(lastUpdated!).inSeconds > 30;
  }

  SeatStatus get seatStatus {
    if (available <= 0) return SeatStatus.full;
    if (available <= (capacity * 0.25).round()) return SeatStatus.limited;
    return SeatStatus.available;
  }

}

enum SeatStatus { available, limited, full }