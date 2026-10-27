import 'bus_type.dart';

/// Represents which seats on a bus are occupied.
/// Key = seat number (as string, e.g. "1", "18")
/// Value = "" (free), "walkin" (driver-added), or passenger UID
class SeatMap {
  final Map<String, String> assignments;

  SeatMap({Map<String, String>? assignments})
      : assignments = assignments ?? {};

  factory SeatMap.empty() => SeatMap();

  factory SeatMap.fromMap(Map<String, dynamic>? m) {
    if (m == null) return SeatMap.empty();
    return SeatMap(
      assignments: m.map((k, v) => MapEntry(k, (v ?? '').toString())),
    );
  }

  Map<String, dynamic> toMap() => assignments;

  bool isOccupied(String seat) => (assignments[seat] ?? '').isNotEmpty;
  bool isFree(String seat) => !isOccupied(seat);
  bool isWalkIn(String seat) => assignments[seat] == 'walkin';
  bool isMine(String seat, String uid) => assignments[seat] == uid;

  int get occupiedCount =>
      assignments.values.where((v) => v.isNotEmpty).length;

  SeatMap copyWith({Map<String, String>? assignments}) =>
      SeatMap(assignments: assignments ?? this.assignments);

  /// Assign a seat. Set [owner] = '' to free it, 'walkin' for walk-in, or UID.
  SeatMap withSeat(String seat, String owner) {
    final next = Map<String, String>.from(assignments);
    if (owner.isEmpty) {
      next.remove(seat);
    } else {
      next[seat] = owner;
    }
    return SeatMap(assignments: next);
  }
}

/// One seat in the visual grid.
class SeatPosition {
  final int number;      // 1..60
  final int row;         // 1..N
  final int column;      // 1..5 for 3+2, 1..4 for 2+2
  final bool isAisle;    // true if this is a gap between seats
  final bool isBackBench;

  const SeatPosition({
    required this.number,
    required this.row,
    required this.column,
    this.isAisle = false,
    this.isBackBench = false,
  });
}

/// Builds the full seat grid for a bus type.
/// Returns rows of seats — each row is a list where some entries are null (aisle gap).
class SeatLayoutBuilder {
  static List<List<SeatPosition?>> buildLayout(BusType type) {
    switch (type) {
      case BusType.ordinary:
        return _build3Plus2();
      case BusType.aircon:
        return _build2Plus2WithBackBench(rows: 12);
      case BusType.p2p:
        return _build2Plus2WithBackBench(rows: 11);
    }
  }

  /// Ordinary 3+2 layout: 3 left, aisle, 2 right. 12 rows × 5 = 60 seats.
  static List<List<SeatPosition?>> _build3Plus2() {
    final rows = <List<SeatPosition?>>[];
    int seat = 1;

    for (var r = 1; r <= 12; r++) {
      final row = <SeatPosition?>[];

      // Left side: 3 seats
      for (var c = 1; c <= 3; c++) {
        row.add(SeatPosition(number: seat, row: r, column: c));
        seat++;
      }

      // Aisle (gap)
      row.add(null);

      // Right side: 2 seats
      for (var c = 4; c <= 5; c++) {
        row.add(SeatPosition(number: seat, row: r, column: c));
        seat++;
      }

      rows.add(row);
    }

    return rows;
  }

  /// Aircon / P2P 2+2 layout with back bench.
  /// Ordinary rows: 2 left, aisle, 2 right.
  /// Back bench: single bench with extra seats.
  /// Aircon → 12 rows × 4 = 48 + back bench of 1 = 49 seats
  /// P2P    → 11 rows × 4 = 44 + back bench of 1 = 45 seats
  static List<List<SeatPosition?>> _build2Plus2WithBackBench({
    required int rows,
  }) {
    final result = <List<SeatPosition?>>[];
    int seat = 1;

    for (var r = 1; r <= rows; r++) {
      final row = <SeatPosition?>[];

      // Left: 2 seats
      for (var c = 1; c <= 2; c++) {
        row.add(SeatPosition(number: seat, row: r, column: c));
        seat++;
      }

      // Aisle
      row.add(null);

      // Right: 2 seats
      for (var c = 3; c <= 4; c++) {
        row.add(SeatPosition(number: seat, row: r, column: c));
        seat++;
      }

      result.add(row);
    }

    // Back bench: 1 extra seat centered
    result.add([
      null,
      SeatPosition(
        number: seat,
        row: rows + 1,
        column: 2,
        isBackBench: true,
      ),
      SeatPosition(
        number: seat + 1,
        row: rows + 1,
        column: 3,
        isBackBench: true,
      ),
      null,
    ].sublist(0, 4));

    return result;
  }
}