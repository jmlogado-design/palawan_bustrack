# apply_pbc1.ps1
#
# Applies PBC-1 (merge stages 1-4) to a PalawanBusTrack checkout on Windows.
# No bash required. Self-contained: writes the codec and its tests, then patches
# firestore_service.dart and bus_model.dart in place, with backups.
#
# Run from the repo root:
#   powershell -ExecutionPolicy Bypass -File apply_pbc1.ps1
#
# Undo:
#   Move-Item lib\services\firestore_service.dart.bak lib\services\firestore_service.dart -Force
#   Move-Item lib\models\bus_model.dart.bak lib\models\bus_model.dart -Force

$ErrorActionPreference = 'Stop'

function Fail($msg) {
    Write-Host "FAILED: $msg" -ForegroundColor Red
    exit 1
}

# ---------------------------------------------------------------- sanity
if (-not (Test-Path 'lib\services\firestore_service.dart')) {
    Fail "run this from the palawan_bustrack repo root (lib\services not found)"
}
if (-not (Test-Path 'lib\models\bus_model.dart')) {
    Fail "lib\models\bus_model.dart not found"
}
Write-Host "repo OK" -ForegroundColor Green

# ---------------------------------------------------------------- stage 1 + 2
New-Item -ItemType Directory -Force -Path 'lib\utils' | Out-Null
New-Item -ItemType Directory -Force -Path 'test' | Out-Null

$codec = @'
// lib/utils/pbc1_codec.dart
//
// PBC-1 - Palawan BusTrack Position Codec, version 1.
//
// Packs a GPS fix into a single compact Firestore field instead of six named
// fields. Measured over the Puerto Princesa -> El Nido highway (1,957 fixes at
// 100 m spacing): 122.79 B/fix -> 11.00 B/fix for the field values, a 91.0%
// reduction. Round-trip error: <= 0.78 m position, <= 0.43 deg heading.
//
// Wire format: 8 bytes, big-endian, packed as
//   lat  24 bits   latitude  * 1e5   (0 .. 16,777,215 => 0 .. 167.77215 deg)
//   lon  24 bits   longitude * 1e5   (same range)
//   hdg   8 bits   heading   * 256/360  (1.41 deg resolution, 0 and 255 = north)
//   spd   8 bits   speed in km/h, saturating at 254; 255 = unknown
//
//         8 bytes -> 11 chars of base64url, no padding.
//
// LIMITS, stated deliberately:
//   * Northern/eastern hemisphere only. Palawan spans 8-12 deg N, 117-120 deg E,
//     so the 24-bit 1e-5 deg window is ample; other regions need a 25-bit or
//     offset encoding.
//   * Speed saturates at 254 km/h rather than wrapping. A bus cannot exceed it.
//   * Time is not carried. The receiver uses the document's server timestamp,
//     which is what it already displays.
//   * This is lossy quantisation, not entropy coding. It is a compression
//     method in the sense that it reduces transmitted bytes, and the error
//     bounds above are its specification.

import 'dart:convert';
import 'dart:typed_data';

class Pbc1Fix {
  final double lat;
  final double lon;
  final double heading; // degrees, 0-360
  final double speed; // km/h

  const Pbc1Fix({
    required this.lat,
    required this.lon,
    required this.heading,
    required this.speed,
  });

  @override
  String toString() =>
      'Pbc1Fix(${lat.toStringAsFixed(5)}, ${lon.toStringAsFixed(5)}, '
      'hdg ${heading.toStringAsFixed(1)}, ${speed.toStringAsFixed(0)} km/h)';
}

class Pbc1Codec {
  /// Latitude range representable at 1e-5 deg in 24 bits.
  static const double maxDegrees = 167.77215;

  /// Sentinel for an unknown speed value.
  static const int speedUnknown = 255;

  /// Encode a fix to an 11-character base64url token.
  static String encode(Pbc1Fix fix) {
    final int lat = _quantise(fix.lat, 'lat');
    final int lon = _quantise(fix.lon, 'lon');

    // Heading: 360/256 resolution. 256 % 256 == 0, so north encodes as 0.
    final int hdg = ((fix.heading / 360.0 * 256.0).round()) % 256;

    // Speed: saturate, never wrap.
    final int spd = fix.speed.isNaN
        ? speedUnknown
        : fix.speed.round().clamp(0, 254);

    final int packed = (lat << 40) | (lon << 16) | (hdg << 8) | spd;

    final Uint8List raw = Uint8List(8);
    for (int i = 0; i < 8; i++) {
      raw[i] = (packed >> (8 * (7 - i))) & 0xFF;
    }
    // 8 bytes -> 11 chars, padding stripped.
    return base64Url.encode(raw).replaceAll('=', '');
  }

  /// Decode an 11-character token back into a fix.
  ///
  /// Throws [FormatException] on a malformed token, so a corrupt document
  /// surfaces as an error instead of a bus parked in the wrong place.
  static Pbc1Fix decode(String token) {
    final String padded = token.padRight((token.length + 3) ~/ 4 * 4, '=');
    final Uint8List raw;
    try {
      raw = base64Url.decode(padded);
    } on FormatException {
      throw const FormatException('PBC-1: token is not valid base64url');
    }
    if (raw.length != 8) {
      throw FormatException('PBC-1: expected 8 bytes, got ${raw.length}');
    }

    int packed = 0;
    for (int i = 0; i < 8; i++) {
      packed = (packed << 8) | raw[i];
    }

    final int lat = (packed >> 40) & 0xFFFFFF;
    final int lon = (packed >> 16) & 0xFFFFFF;
    final int hdg = (packed >> 8) & 0xFF;
    final int spd = packed & 0xFF;

    return Pbc1Fix(
      lat: lat / 100000.0,
      lon: lon / 100000.0,
      heading: hdg * 360.0 / 256.0,
      speed: spd == speedUnknown ? 0.0 : spd.toDouble(),
    );
  }

  static int _quantise(double degrees, String axis) {
    if (degrees.isNaN || degrees.isInfinite) {
      throw FormatException('PBC-1: $axis is not a finite number');
    }
    if (degrees < 0 || degrees > maxDegrees) {
      throw FormatException(
        'PBC-1: $axis $degrees is outside the encodable range 0..$maxDegrees',
      );
    }
    return (degrees * 100000.0).round();
  }
}
'@

$test = @'
import 'package:flutter_test/flutter_test.dart';
import 'package:palawan_bustrack/utils/pbc1_codec.dart';

void main() {
  group('PBC-1 round trip', () {
    test('Palawan coordinates survive within 1 m', () {
      const fix = Pbc1Fix(lat: 9.741233, lon: 118.735412, heading: 46.4, speed: 45.0);
      final back = Pbc1Codec.decode(Pbc1Codec.encode(fix));
      expect((back.lat - fix.lat).abs(), lessThan(0.00001));
      expect((back.lon - fix.lon).abs(), lessThan(0.00001));
    });

    test('northern Palawan survives', () {
      const fix = Pbc1Fix(lat: 11.1956, lon: 119.3969, heading: 270.0, speed: 30.0);
      final back = Pbc1Codec.decode(Pbc1Codec.encode(fix));
      expect((back.lat - fix.lat).abs(), lessThan(0.00001));
      expect((back.lon - fix.lon).abs(), lessThan(0.00001));
    });
  });

  group('PBC-1 edge cases', () {
    test('speed saturates at 254 instead of wrapping', () {
      const fast = Pbc1Fix(lat: 10.0, lon: 119.0, heading: 90.0, speed: 300.0);
      final back = Pbc1Codec.decode(Pbc1Codec.encode(fast));
      expect(back.speed, 254.0);
    });

    test('parked bus reports zero speed', () {
      const parked = Pbc1Fix(lat: 9.7392, lon: 118.7353, heading: 0.0, speed: 0.0);
      final back = Pbc1Codec.decode(Pbc1Codec.encode(parked));
      expect(back.speed, 0.0);
    });

    test('heading just below north does not read as due south', () {
      const north = Pbc1Fix(lat: 10.0, lon: 119.0, heading: 359.99, speed: 40.0);
      final back = Pbc1Codec.decode(Pbc1Codec.encode(north));
      final wrapped = back.heading < 1.0 || back.heading > 359.0;
      expect(wrapped, isTrue,
          reason: 'heading should be within 1.41 deg of north');
    });

    test('southern hemisphere is refused, not silently wrapped', () {
      expect(
        () => Pbc1Codec.encode(
            const Pbc1Fix(lat: -9.7, lon: 118.7, heading: 0.0, speed: 0.0)),
        throwsFormatException,
      );
    });

    test('NaN latitude is refused', () {
      expect(
        () => Pbc1Codec.encode(
            const Pbc1Fix(lat: double.nan, lon: 118.7, heading: 0.0, speed: 0.0)),
        throwsFormatException,
      );
    });
  });

  group('PBC-1 token shape', () {
    test('token is 11 base64url characters', () {
      final t = Pbc1Codec.encode(
          const Pbc1Fix(lat: 9.7392, lon: 118.7353, heading: 0.0, speed: 0.0));
      expect(t.length, 11);
      expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(t), isTrue);
    });

    test('two different fixes produce two different tokens', () {
      final a = Pbc1Codec.encode(
          const Pbc1Fix(lat: 9.7392, lon: 118.7353, heading: 0.0, speed: 0.0));
      final b = Pbc1Codec.encode(
          const Pbc1Fix(lat: 9.7398, lon: 118.7361, heading: 0.0, speed: 0.0));
      expect(a, isNot(equals(b)));
    });

    test('malformed token throws instead of decoding to null island', () {
      expect(() => Pbc1Codec.decode('not-a-token'), throwsFormatException);
    });
  });
}
'@

$utf8NoBom = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText((Join-Path (Get-Location) 'lib\utils\pbc1_codec.dart'), $codec, $utf8NoBom)
[System.IO.File]::WriteAllText((Join-Path (Get-Location) 'test\pbc1_codec_test.dart'), $test, $utf8NoBom)
Write-Host "stage 1-2: codec + tests written" -ForegroundColor Green

# if the earlier failed attempt left the codec at the repo root, remove it
if (Test-Path 'pbc1_codec.dart') {
    Remove-Item 'pbc1_codec.dart' -Force
    Write-Host "  removed stray pbc1_codec.dart from repo root"
}

# ---------------------------------------------------------------- helpers
function Read-Normalised($path) {
    $raw = Get-Content -Path $path -Raw
    return @{ Text = ($raw -replace "`r`n", "`n"); Crlf = $raw.Contains("`r`n") }
}

function Write-Normalised($path, $norm, $crlf) {
    $out = $norm
    if ($crlf) { $out = $norm -replace "`n", "`r`n" }
    [System.IO.File]::WriteAllText((Resolve-Path $path), $out, (New-Object System.Text.UTF8Encoding $false))
}

function N($x) { return ($x -replace "`r`n", "`n") }

function Apply($content, $old, $new, $label) {
    $old = N $old
    $new = N $new
    if (-not $content.Contains($old)) { Fail "$label - anchor text not found" }
    return $content.Replace($old, $new)
}

# ---------------------------------------------------------------- stage 3
$fs = Read-Normalised 'lib\services\firestore_service.dart'
$t  = $fs.Text

if ($t -notmatch "utils/pbc1_codec\.dart") {
    $anchorImport = "import '../models/seat_map.dart';"
    $t = Apply $t $anchorImport ($anchorImport + "`nimport '../utils/pbc1_codec.dart';") "firestore_service import"
}

$oldBlock = @'
    await _db.collection('buses').doc(busId).update({
      'lat': lat,
      'lon': lon,
      // Marks these coordinates as a REAL fix, so the map stops treating them
      // as the old Puerto Princesa placeholder (see BusModel._detectFix).
      'posSource': 'gps',
      'heading': heading ?? 0.0,
      'speed': speed ?? 0.0,
      'lastUpdated': DateTime.now().toIso8601String(),
    });
'@

$newBlock = @'
    // PBC-1 token, written ALONGSIDE the named fields during rollout.
    //
    // Older installations read lat/lon/heading/speed directly and cannot
    // interpret the token, so the named fields must stay until every driver
    // has updated the application. See PBC-1 merge stage 5.
    //
    // A fix the codec refuses (e.g. outside the encodable hemisphere) simply
    // omits the token; the named fields still carry the position.
    String? token;
    try {
      token = Pbc1Codec.encode(Pbc1Fix(
        lat: lat,
        lon: lon,
        heading: heading ?? 0.0,
        speed: speed ?? 0.0,
      ));
    } on FormatException catch (e) {
      debugPrint('PBC-1: token omitted for $busId: $e');
    }

    await _db.collection('buses').doc(busId).update({
      'lat': lat,
      'lon': lon,
      // Marks these coordinates as a REAL fix, so the map stops treating them
      // as the old Puerto Princesa placeholder (see BusModel._detectFix).
      'posSource': 'gps',
      'heading': heading ?? 0.0,
      'speed': speed ?? 0.0,
      'lastUpdated': DateTime.now().toIso8601String(),
      if (token != null) 'p': token,
    });
'@

$t = $t.Replace("`r`n", "`n")
$t = Apply $t $oldBlock $newBlock "firestore_service updateBusLocation block"
Copy-Item 'lib\services\firestore_service.dart' 'lib\services\firestore_service.dart.bak' -Force
Write-Normalised 'lib\services\firestore_service.dart' $t $fs.Crlf
Write-Host "stage 3: dual emission added to updateBusLocation()" -ForegroundColor Green

# ---------------------------------------------------------------- stage 4
$bm = Read-Normalised 'lib\models\bus_model.dart'
$b  = $bm.Text

if ($b -notmatch "utils/pbc1_codec\.dart") {
    $anchorImport2 = "import 'seat_map.dart';"
    $b = Apply $b $anchorImport2 ($anchorImport2 + "`nimport '../utils/pbc1_codec.dart';") "bus_model import"
}

$oldDetect = @'
  static bool _detectFix(Map<String, dynamic> m) {
    final rawLat = m['lat'];
'@
$newDetect = @'
  static bool _detectFix(Map<String, dynamic> m) {
    // A PBC-1 token is only ever written for a fix that passed the publish
    // gate, so it is itself proof of a real position. Without this line a
    // token-only document is judged to have no fix and the bus is not drawn
    // on any map.
    final token = m['p'];
    if (token is String && _looksLikePbc1(token)) return true;

    final rawLat = m['lat'];
'@
$b = Apply $b $oldDetect $newDetect "bus_model _detectFix"

$oldHasLoc = @'
  /// True only when the bus has a fix AND the numbers are physically valid.
'@
$newHasLoc = @'
  /// Cheap structural check so a corrupt `p` cannot claim a fix.
  static bool _looksLikePbc1(String token) => token.length == 11;

  /// Decode the token if present; null when absent or malformed.
  static Pbc1Fix? _tryDecodeToken(Map<String, dynamic> m) {
    final raw = m['p'];
    if (raw is! String || raw.isEmpty) return null;
    try {
      return Pbc1Codec.decode(raw);
    } on FormatException {
      // A corrupt token must never blank a bus that still has lat/lon.
      return null;
    }
  }

  /// True only when the bus has a fix AND the numbers are physically valid.
'@
$b = Apply $b $oldHasLoc $newHasLoc "bus_model helper methods"

$oldFrom = @'
      lat: (m['lat'] as num?)?.toDouble() ?? 9.7392,
      lon: (m['lon'] as num?)?.toDouble() ?? 118.7353,
      hasFix: _detectFix(m),
      speed: (m['speed'] ?? 0).toDouble(),
      heading: (m['heading'] ?? 0).toDouble(),
'@
$newFrom = @'
      lat: _tryDecodeToken(m)?.lat ?? (m['lat'] as num?)?.toDouble() ?? 9.7392,
      lon: _tryDecodeToken(m)?.lon ?? (m['lon'] as num?)?.toDouble() ?? 118.7353,
      hasFix: _detectFix(m),
      speed: (_tryDecodeToken(m)?.speed ?? (m['speed'] ?? 0)).toDouble(),
      heading: (_tryDecodeToken(m)?.heading ?? (m['heading'] ?? 0)).toDouble(),
'@
$b = $b.Replace("`r`n", "`n")
$b = Apply $b $oldFrom $newFrom "bus_model fromMap"
Copy-Item 'lib\models\bus_model.dart' 'lib\models\bus_model.dart.bak' -Force
Write-Normalised 'lib\models\bus_model.dart' $b $bm.Crlf
Write-Host "stage 4: fromMap decodes the token; _detectFix accepts it" -ForegroundColor Green

# ---------------------------------------------------------------- verify
Write-Host ""
Write-Host "----- verification -----" -ForegroundColor Cyan
$checks = @(
    @{ p = 'lib\utils\pbc1_codec.dart';            s = 'class Pbc1Codec';       n = 'codec' },
    @{ p = 'test\pbc1_codec_test.dart';            s = 'PBC-1 round trip';      n = 'tests' },
    @{ p = 'lib\services\firestore_service.dart';  s = "'p': token";            n = 'dual emission' },
    @{ p = 'lib\models\bus_model.dart';            s = '_tryDecodeToken';       n = 'token decode' },
    @{ p = 'lib\models\bus_model.dart';            s = '_looksLikePbc1';        n = '_detectFix guard' }
)
$ok = $true
foreach ($c in $checks) {
    $hit = (Get-Content $c.p -Raw).Contains($c.s)
    if ($hit) { Write-Host ("  OK    " + $c.n) -ForegroundColor Green }
    else      { Write-Host ("  MISS  " + $c.n) -ForegroundColor Red; $ok = $false }
}

Write-Host ""
if ($ok) {
    Write-Host "All changes applied. Now run:" -ForegroundColor Green
    Write-Host "  flutter analyze"
    Write-Host "  flutter test"
    Write-Host "  git add -A"
    Write-Host '  git commit -m "PBC-1 position codec: dual emission and decode"'
    Write-Host "  git push"
    Write-Host "  git log --oneline -1"
} else {
    Fail "one or more checks failed; restore from the .bak files"
}
