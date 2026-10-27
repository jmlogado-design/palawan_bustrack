class PickupModel {
  final String id;
  final String reservationId;
  final String busId;
  final String passengerName;
  final int seats;
  final String status;
  final DateTime timestamp;

  PickupModel({
    required this.id,
    required this.reservationId,
    required this.busId,
    required this.passengerName,
    required this.seats,
    this.status = 'pending',
    required this.timestamp,
  });

  Map<String, dynamic> toMap() => {
    'id': id,
    'reservationId': reservationId,
    'busId': busId,
    'passengerName': passengerName,
    'seats': seats,
    'status': status,
    'timestamp': timestamp.toIso8601String(),
  };

  factory PickupModel.fromMap(Map<String, dynamic> m) => PickupModel(
    id: m['id'] ?? '',
    reservationId: m['reservationId'] ?? '',
    busId: m['busId'] ?? '',
    passengerName: m['passengerName'] ?? '',
    seats: m['seats'] ?? 1,
    status: m['status'] ?? 'pending',
    timestamp: DateTime.tryParse(m['timestamp'] ?? '') ?? DateTime.now(),
  );
}