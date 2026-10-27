/// Helpers for showing seat availability in a 2D-style layout.
class SeatLabel {
  /// Format: "Available: [1][2][3] [4][5]" showing which seats are free.
  ///
  /// The bus is drawn as 5 seats per row:
  ///   [1] [2] [3]   [4] [5]   ← Row 1
  ///   [6] [7] [8]   [9] [10]  ← Row 2
  ///   ...
  static String format({required int capacity, required int available}) {
    if (available >= capacity) return 'All $capacity seats free';
    if (available == 0) return 'FULL';
    return '$available of $capacity seats free';
  }

  /// Short version for stat tiles.
  static String short({required int capacity, required int available}) {
    return '$available/$capacity';
  }
}