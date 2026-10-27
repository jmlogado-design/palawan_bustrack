class DepartureSchedule {
  final DateTime? departureTime;
  final String? originTerminal;
  final String? destinationTerminal;

  DepartureSchedule({
    this.departureTime,
    this.originTerminal,
    this.destinationTerminal,
  });

  Map<String, dynamic> toMap() => {
        'departureTime': departureTime?.toIso8601String(),
        'originTerminal': originTerminal,
        'destinationTerminal': destinationTerminal,
      };

  factory DepartureSchedule.fromMap(Map<String, dynamic>? m) {
    if (m == null) return DepartureSchedule();
    return DepartureSchedule(
      departureTime: m['departureTime'] != null
          ? DateTime.tryParse(m['departureTime'])
          : null,
      originTerminal: m['originTerminal'],
      destinationTerminal: m['destinationTerminal'],
    );
  }

  static String format(DateTime? dt) {
    if (dt == null) return 'Not set';
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final m = months[dt.month - 1];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    return '$m ${dt.day} · $h:$min $ampm';
  }
}