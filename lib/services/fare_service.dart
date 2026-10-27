import 'dart:math' as math;

import '../utils/palawan_routes.dart';

class FareService {
  /// Fare rate per kilometer in PHP.
  static const double ratePerKm = 2.25;

  /// Terminal fee (CHERRY buses) in PHP.
  static const double terminalFee = 50.0;

  /// Minimum fare even for very short distances.
  static const double minimumFare = 15.0;

  /// Calculate the straight-line (great-circle) distance in km
  /// between two coordinates using the Haversine formula.
  static double distanceKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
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

  /// Compute the straight-line distance between two barangays.
  /// Returns null if coordinates aren't available for either.
  static double? distanceBetweenBarangays(String from, String to) {
    final a = PalawanRoutes.coordsOf(from);
    final b = PalawanRoutes.coordsOf(to);
    if (a == null || b == null) return null;

    return distanceKm(a['lat']!, a['lon']!, b['lat']!, b['lon']!);
  }

  /// Compute the fare between two barangays, applying passenger discount.
  /// Returns null if distance can't be determined.
  static double? fareBetweenBarangays({
    required String from,
    required String to,
    required int seats,
    required String passengerType,
  }) {
    final distKm = distanceBetweenBarangays(from, to);
    if (distKm == null) return null;

    final basePerSeat = math.max(distKm * ratePerKm, minimumFare);
    final subtotal = basePerSeat * seats;

    final discount = _discountFactor(passengerType);
    return subtotal * discount;
  }

  /// Distance to add for road winding factor.
  /// Straight-line Haversine underestimates road distance.
  /// Multiply by this factor to approximate road distance.
  /// 1.2 is a common average for national highways.
  static const double roadFactor = 1.2;

  /// Fare using the road-adjusted distance.
  static double? roadFareBetweenBarangays({
    required String from,
    required String to,
    required int seats,
    required String passengerType,
  }) {
    final distKm = distanceBetweenBarangays(from, to);
    if (distKm == null) return null;

    final roadKm = distKm * roadFactor;
    final basePerSeat = math.max(roadKm * ratePerKm, minimumFare);
    final subtotal = basePerSeat * seats;

    final discount = _discountFactor(passengerType);
    return subtotal * discount;
  }

  static double _discountFactor(String passengerType) {
    switch (passengerType) {
      case 'student':
      case 'senior':
      case 'pwd':
        return 0.80; // 20% off
      default:
        return 1.0;
    }
  }

  /// Human-readable passenger type label.
  static String typeLabel(String type) {
    switch (type) {
      case 'student':
        return 'Student';
      case 'senior':
        return 'Senior';
      case 'pwd':
        return 'PWD';
      default:
        return 'Regular';
    }
  }

  /// True if the passenger type gets a discount.
  static bool isDiscounted(String type) => type != 'regular';

  static double _toRad(double deg) => deg * math.pi / 180.0;
}