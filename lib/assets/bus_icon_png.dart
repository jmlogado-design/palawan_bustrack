// GENERATED FILE - do not edit by hand.
//
// The live-bus marker picture, stored as PNG bytes inside the program itself.
//
// Why not a normal asset?
//   * an asset must also be listed in pubspec.yaml, and a missing/mis-declared
//     asset makes `BitmapDescriptor.asset(...)` fail through
//     FlutterError.reportError, which try/catch CANNOT stop - that is the
//     "Unable to load asset" crash you already hit twice;
//   * this way there is nothing to declare, nothing to forget, and nothing to
//     break when you copy files around.
//
// Source picture: assets/images/bus_icon.png (128x128, top-down bus, points up).
// Bus latitude/longitude are used to rotate it via Marker.rotation.
import 'dart:convert';
import 'dart:typed_data';

/// PNG bytes of the bus marker (128x128, transparent background).
final Uint8List kBusIconBytes = base64Decode(_kBusIconPngBase64);

const String _kBusIconPngBase64 =
    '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';

/// Kept for readability in logs: how many bytes the marker picture is.
const int kBusIconByteLength = 5797;
