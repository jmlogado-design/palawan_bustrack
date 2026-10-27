import 'palawan_routes.dart';

/// DEPRECATED — use PalawanRoutes instead.
/// Kept only for backward compatibility during migration.
class Municipalities {
  /// All barangays across both routes.
  static List<String> get all => PalawanRoutes.allBarangays;

  /// Returns barangays for the given route.
  /// Old callers passed a municipality name; we now map that to a route.
  static List<String> barangaysOf(String municipality) {
    // If the caller passed a route name, return its barangays
    if (PalawanRoutes.barangaysByRoute.containsKey(municipality)) {
      return PalawanRoutes.barangaysByRoute[municipality]!;
    }
    // Otherwise return all barangays
    return PalawanRoutes.allBarangays;
  }
}