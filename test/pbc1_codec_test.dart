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