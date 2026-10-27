/// Bus types available in the Philippines.
enum BusType {
  aircon, // 2+2 layout, 49 seats
  ordinary, // 3+2 layout, 60 seats
  p2p, // 2+2 layout, 45 seats
}

extension BusTypeInfo on BusType {
  String get label {
    switch (this) {
      case BusType.aircon:
        return 'Air-conditioned';
      case BusType.ordinary:
        return 'Ordinary';
      case BusType.p2p:
        return 'P2P Modern';
    }
  }

  String get layoutLabel {
    switch (this) {
      case BusType.aircon:
        return '2+2 Layout';
      case BusType.ordinary:
        return '3+2 Layout';
      case BusType.p2p:
        return '2+2 Layout';
    }
  }

  int get totalSeats {
    switch (this) {
      case BusType.aircon:
        return 49;
      case BusType.ordinary:
        return 60;
      case BusType.p2p:
        return 45;
    }
  }

  double get baseFare {
    switch (this) {
      case BusType.aircon:
        return 30.0;
      case BusType.ordinary:
        return 20.0;
      case BusType.p2p:
        return 50.0;
    }
  }

  /// Terminal fee (CHERRY only for now).
  double get terminalFee {
    switch (this) {
      case BusType.aircon:
        return 0.0;
      case BusType.ordinary:
        return 50.0; // CHERRY
      case BusType.p2p:
        return 0.0;
    }
  }

  /// Seats per row (left, right) for visual layout.
  List<int> get rowPattern {
    switch (this) {
      case BusType.aircon:
        return [2, 2];
      case BusType.ordinary:
        return [3, 2];
      case BusType.p2p:
        return [2, 2];
    }
  }

  int get rowCount {
    switch (this) {
      case BusType.aircon:
        return 12;
      case BusType.ordinary:
        return 12;
      case BusType.p2p:
        return 11;
    }
  }

  String get shortBadge {
    switch (this) {
      case BusType.aircon:
        return 'Aircon 2+2';
      case BusType.ordinary:
        return 'Ordinary 3+2';
      case BusType.p2p:
        return 'P2P 2+2';
    }
  }
}

BusType busTypeFromString(String? s) {
  switch (s) {
    case 'aircon':
      return BusType.aircon;
    case 'p2p':
      return BusType.p2p;
    case 'ordinary':
    default:
      return BusType.ordinary;
  }
}