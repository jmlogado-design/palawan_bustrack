// lib/models/passenger_ping.dart — NEW FILE
//
// One "I'm waiting for the bus" ping from a passenger's phone.
//
// The bus personnel sees these on the Route map, but ONLY for passengers who
// have a booking on his bus AND who pressed "I'm waiting for the bus". Nothing
// is published while that button is off.
import 'dart:math' as math;

class PassengerPing {
  /// Firebase uid of the passenger (never shown to other passengers).
  final String uid;

  /// Display name, so the driver knows who to look for.
  final String name;

  /// The bus this passenger is waiting for. The driver only ever receives the
  /// pings that match his own bus id.
  final String busId;

  final int seats;
  final String fromBarangay;
  final String toBarangay;

  final double lat;
  final double lon;

  /// GPS accuracy in metres, as reported by the phone.
  final double accuracy;

  final DateTime updatedAt;

  /// 'waiting' while the passenger wants to be seen, 'pickedUp' once the
  /// driver confirms, 'cancelled' after a cancel.
  final String status;

  const PassengerPing({
    required this.uid,
    required this.name,
    required this.busId,
    required this.lat,
    required this.lon,
    required this.updatedAt,
    this.seats = 1,
    this.fromBarangay = '',
    this.toBarangay = '',
    this.accuracy = 0,
    this.status = 'waiting',
  });

  /// A ping older than this is not shown any more: the phone was closed, the
  /// passenger walked away, or the battery died. Prevents a driver from
  /// chasing a stale pin.
  static const Duration maxAge = Duration(minutes: 6);

  bool get isWaiting => status == 'waiting';

  bool get hasLocation {
    if (lat.isNaN || lon.isNaN) return false;
    if (lat == 0 && lon == 0) return false;
    if (lat.abs() > 90 || lon.abs() > 180) return false;
    return true;
  }

  bool isStaleAt(DateTime now) =>
      now.difference(updatedAt) > maxAge || updatedAt.isAfter(now);

  bool get isStale => isStaleAt(DateTime.now());

  /// Should this ping be drawn for the driver right now?
  bool isVisibleAt(DateTime now) => isWaiting && hasLocation && !isStaleAt(now);

  bool get isVisible => isVisibleAt(DateTime.now());

  /// Straight-line distance from a point (the bus) in kilometres.
  double distanceKmTo(double otherLat, double otherLon) {
    const earthKm = 6371.0;
    const d2r = math.pi / 180.0;
    final dLat = (otherLat - lat) * d2r;
    final dLon = (otherLon - lon) * d2r;
    final h = math.pow(math.sin(dLat / 2), 2) +
        math.cos(lat * d2r) *
            math.cos(otherLat * d2r) *
            math.pow(math.sin(dLon / 2), 2);
    return 2 * earthKm * math.asin(h > 1 ? 1 : math.sqrt(h));
  }

  String distanceLabelFrom(double busLat, double busLon) {
    final km = distanceKmTo(busLat, busLon);
    if (km < 1) return '${(km * 1000).round()} m from you';
    return '${km.toStringAsFixed(1)} km from you';
  }

  Map<String, dynamic> toMap() => {
        'uid': uid,
        'name': name,
        'busId': busId,
        'seats': seats,
        'fromBarangay': fromBarangay,
        'toBarangay': toBarangay,
        'lat': lat,
        'lon': lon,
        'accuracy': accuracy,
        'updatedAt': updatedAt.toIso8601String(),
        'status': status,
      };

  factory PassengerPing.fromMap(Map<String, dynamic> m) => PassengerPing(
        uid: (m['uid'] ?? '').toString(),
        name: (m['name'] ?? 'Passenger').toString(),
        busId: (m['busId'] ?? '').toString(),
        seats: (m['seats'] is num) ? (m['seats'] as num).toInt() : 1,
        fromBarangay: (m['fromBarangay'] ?? '').toString(),
        toBarangay: (m['toBarangay'] ?? '').toString(),
        lat: (m['lat'] is num) ? (m['lat'] as num).toDouble() : 0,
        lon: (m['lon'] is num) ? (m['lon'] as num).toDouble() : 0,
        accuracy: (m['accuracy'] is num) ? (m['accuracy'] as num).toDouble() : 0,
        updatedAt: DateTime.tryParse((m['updatedAt'] ?? '').toString()) ??
            DateTime.fromMillisecondsSinceEpoch(0),
        status: (m['status'] ?? 'waiting').toString(),
      );

  PassengerPing copyWith({
    double? lat,
    double? lon,
    double? accuracy,
    DateTime? updatedAt,
    String? status,
  }) =>
      PassengerPing(
        uid: uid,
        name: name,
        busId: busId,
        seats: seats,
        fromBarangay: fromBarangay,
        toBarangay: toBarangay,
        lat: lat ?? this.lat,
        lon: lon ?? this.lon,
        accuracy: accuracy ?? this.accuracy,
        updatedAt: updatedAt ?? this.updatedAt,
        status: status ?? this.status,
      );
}
