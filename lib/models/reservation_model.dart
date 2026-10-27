class ReservationModel {
  final String id;
  final String busId;
  final String busPlate;
  final String busRoute;
  final String passengerUid;
  final String passengerName;
  final int seats;
  final List<String> seatNumbers;
  final String fromBarangay;
  final String toBarangay;
  final String passengerType;
  final double fare;
  final double distanceKm;
  final DateTime timestamp;
  final DateTime? departureTime;
  final bool cancelled;
  final bool driverAccepted;

  ReservationModel({
    required this.id,
    required this.busId,
    required this.busPlate,
    required this.busRoute,
    required this.passengerUid,
    required this.passengerName,
    required this.seats,
    this.seatNumbers = const [],
    required this.fromBarangay,
    required this.toBarangay,
    required this.passengerType,
    required this.fare,
    this.distanceKm = 0.0,
    required this.timestamp,
    this.departureTime,
    this.cancelled = false,
    this.driverAccepted = false,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'busId': busId,
    'busPlate': busPlate,
    'busRoute': busRoute,
    'passengerUid': passengerUid,
    'passengerName': passengerName,
    'seats': seats,
    'seatNumbers': seatNumbers,
    'fromBarangay': fromBarangay,
    'toBarangay': toBarangay,
    'passengerType': passengerType,
    'fare': fare,
    'distanceKm': distanceKm,
    'timestamp': timestamp.toIso8601String(),
    'departureTime': departureTime?.toIso8601String(),
    'cancelled': cancelled,
    'driverAccepted': driverAccepted,
  };

  factory ReservationModel.fromMap(Map<String, dynamic> m) =>
      ReservationModel(
        id: m['id'] ?? '',
        busId: m['busId'] ?? '',
        busPlate: m['busPlate'] ?? '',
        busRoute: m['busRoute'] ?? '',
        passengerUid: m['passengerUid'] ?? '',
        passengerName: m['passengerName'] ?? '',
        seats: m['seats'] ?? 1,
        seatNumbers: ((m['seatNumbers'] ?? []) as List)
            .map((e) => e.toString())
            .toList(),
        fromBarangay: m['fromBarangay'] ?? m['from'] ?? '',
        toBarangay: m['toBarangay'] ?? m['to'] ?? '',
        passengerType: m['passengerType'] ?? 'regular',
        fare: (m['fare'] ?? 0).toDouble(),
        distanceKm: (m['distanceKm'] ?? 0).toDouble(),
        timestamp: DateTime.tryParse(m['timestamp'] ?? '') ?? DateTime.now(),
        departureTime: m['departureTime'] != null
            ? DateTime.tryParse(m['departureTime'])
            : null,
        cancelled: m['cancelled'] ?? false,
        driverAccepted: m['driverAccepted'] ?? false,
      );

  /// Legacy getter for code that still uses `from`.
  String get from => fromBarangay;
  String get to => toBarangay;
}