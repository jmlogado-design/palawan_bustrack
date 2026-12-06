// lib/widgets/map_markers.dart — NEW FILE (round 14)
//
// ONE place that decides what a marker looks like, so the passenger map, the
// bus-personnel map and the admin monitor can never disagree again.
//
//   * BUS          -> the bus picture (lib/assets/bus_icon_png.dart, embedded
//                     bytes). Same picture on every map, laid flat and rotated
//                     to the heading, exactly like the personnel see their own
//                     vehicle. It is used for stale buses too: the position is
//                     the last known one, and staleness is written in the info
//                     window / ETA card instead of changing the picture.
//   * PASSENGER    -> assets/images/user_icon.png, i.e. the passenger picture
//                     from the project's own images folder.
//
// WHY BYTES AND NOT BitmapDescriptor.asset():
//   asset() reports failures through FlutterError.reportError, which cannot be
//   caught, and it used to take whole screens down. Loading the file with
//   rootBundle inside a try/catch and handing the bytes to fromBytes keeps the
//   failure local: no passenger picture simply means the fallback pin is used.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show rootBundle;
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../assets/bus_icon_png.dart';
import '../assets/passenger_icon_png.dart';

/// The passenger picture, taken from the project's images folder.
const String kPassengerMarkerAsset = 'assets/images/user_icon.png';

/// Markers are drawn at their bitmap size, so the 512 px source is scaled down
/// once at load time; otherwise a passenger would cover the whole map.
const int kMarkerIconPixels = 72;

class MapMarkers {
  MapMarkers._();

  static BitmapDescriptor? _bus;
  static BitmapDescriptor? _passenger;
  static bool _passengerTried = false;

  /// Where the passenger picture came from: 'asset', 'embedded' or 'none'.
  /// A test (or the Settings help page) can show this.
  static String passengerIconSource = 'none';

  /// The bus picture. Built once from the embedded bytes: no asset lookup, so it
  /// can never fail at runtime.
  static BitmapDescriptor get busIcon =>
      _bus ??= BitmapDescriptor.fromBytes(kBusIconBytes);

  /// The passenger picture, or null when it could not be loaded (tests, a
  /// stripped asset): callers fall back to a coloured default pin.
  static BitmapDescriptor? get passengerIcon => _passenger;

  /// Loads the passenger picture once. Safe to call from initState.
  ///
  /// Order: the project's own assets/images/user_icon.png (if you declare it in
  /// pubspec.yaml), then the embedded copy, so a passenger marker is always
  /// there.
  static Future<BitmapDescriptor?> loadPassengerIcon() async {
    if (_passengerTried) return _passenger;
    _passengerTried = true;

    _passenger = await _descriptorFromAsset(kPassengerMarkerAsset);
    if (_passenger != null) {
      passengerIconSource = 'asset';
      return _passenger;
    }

    // The embedded picture is already marker-sized (128 x 128), so it needs no
    // decode step: this path is synchronous and cannot stall on a slow engine.
    _passenger = BitmapDescriptor.fromBytes(kPassengerIconBytes);
    passengerIconSource = 'embedded';
    return _passenger;
  }

  static Future<BitmapDescriptor?> _descriptorFromAsset(String path) async {
    try {
      final data = await rootBundle.load(path);
      final raw = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      // A big source picture (e.g. a 512 px export) is shrunk once; if the
      // platform is slow or cannot decode it, the original bytes are used and
      // the marker still appears.
      final scaled = await _scaledPng(raw, kMarkerIconPixels)
          .timeout(const Duration(seconds: 2), onTimeout: () => null);
      return BitmapDescriptor.fromBytes(scaled ?? raw);
    } catch (_) {
      // Missing file, unreadable image, no engine: the caller uses a pin.
      return null;
    }
  }

  /// Re-encodes [bytes] at [edge] x [edge]; null when the platform cannot decode
  /// it, in which case the original bytes are used.
  static Future<Uint8List?> _scaledPng(Uint8List bytes, int edge) async {
    try {
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: edge,
        targetHeight: edge,
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(format: ui.ImageByteFormat.png);
      frame.image.dispose();
      codec.dispose();
      return data?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// Test hook: forget what was loaded so a test can start from scratch.
  static void reset() {
    _bus = null;
    _passenger = null;
    _passengerTried = false;
    passengerIconSource = 'none';
  }
}
