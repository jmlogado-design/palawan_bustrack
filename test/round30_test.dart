// ROUND 30 — two things the user asked for:
//
//   1. "booking accepted: ufgiwfhv9whdf9qhfdu… remove the unnecessary letters"
//      -> activity-log lines show a short, readable id (ufgiwf…) instead of a
//         20-character Firestore document id.
//
//   2. "make a permanent data where 60 passenger in 2 days on october 28 and
//      29 … only passenger from Brooke's Point … 20% students 10% senior and
//      2% pwd but not exactly … only two buses bus 101 and bus 202"
//      -> lib/utils/demo_seed.dart builds exactly that dataset, and
//         tool/seed_beta_data.dart writes it into Firestore as real documents.
//
// What this file pins down:
//   * shortId() behaviour, including the exact string from the user's message;
//   * the dataset totals: 60 passengers, 2 days, 2 buses, 4 bus-days;
//   * every passenger boards in Brooke's Point (checked against PalawanRoutes,
//     not against a hand-typed list);
//   * the type mix lands on 20% / 10% / ~2% (approximate on purpose);
//   * the money: each fare equals what FareService charges for that trip, so
//     the Reports tab and the booking screen can never disagree;
//   * the seed is idempotent (same ids every run) and never touches buses;
//   * the whole set shows up correctly in buildReport() — 60 passengers, 4
//     departures, and it is dated 28/29 Oct, not "today".
//
// No Firebase is used: every check is pure Dart, so `flutter test` runs offline.
import 'package:bus_track/models/reservation_model.dart';
import 'package:bus_track/services/fare_service.dart';
import 'package:bus_track/utils/analytics.dart';
import 'package:bus_track/utils/demo_seed.dart';
import 'package:bus_track/utils/palawan_routes.dart';
import 'package:bus_track/utils/short_id.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // =========================================================================
  // 1. Short ids in the activity log
  // =========================================================================
  group('short id in log messages', () {
    test('the id from the user\'s screenshot is shortened', () {
      const raw = 'ufgiwfhv9whdf9qhfduAb12';
      final short = shortId(raw);
      expect(short, 'ufgiwf…');
      expect(short.length, lessThanOrEqualTo(8));

      // What the admin feed now reads.
      final line = 'Booking accepted by driver: $short';
      expect(line, 'Booking accepted by driver: ufgiwf…');
      expect(line.contains(raw), isFalse);
    });

    test('ids that are already short are left alone', () {
      expect(shortId('bus101'), 'bus101');
      expect(shortId('abc123'), 'abc123');
      expect(shortId('12345678'), '12345678');
      expect(shortId('123456789'), '123456…');
    });

    test('whitespace and empty ids never leave a hole in the sentence', () {
      expect(shortId('   '), '-');
      expect(shortId(''), '-');
      expect(shortId('  ufgiwfhv9whdf9qhfduAb12  '), 'ufgiwf…');
    });

    test('a pickup document keeps its pk_ prefix', () {
      expect(shortPrefixedId('pk_ufgiwfhv9whdf9qhfduAb12'), 'pk_ufgiwf…');
      // Nothing to prefix: falls back to the plain shortening.
      expect(shortPrefixedId('ufgiwfhv9whdf9qhfduAb12'), 'ufgiwf…');
    });

    test('shortId is usable from every call site the service uses', () {
      const id = 'ufgiwfhv9whdf9qhfduAb12';
      expect('Booking cancelled: ${shortId(id)}', 'Booking cancelled: ufgiwf…');
      expect('Strike added to user ${shortId(id)}',
          'Strike added to user ufgiwf…');
      expect('Bus ${shortId(id)} seats reset to 60',
          'Bus ufgiwf… seats reset to 60');
      expect('Pickup ${shortPrefixedId('pk_$id')} → pickedUp',
          'Pickup pk_ufgiwf… → pickedUp');
    });
  });

  // =========================================================================
  // 2. The beta dataset
  // =========================================================================
  group('beta dataset', () {
    final data = buildDemoDataset();

    test('60 documents, 60 passengers, two days, two buses', () {
      expect(data.bookings, 60);
      expect(data.reservations.length, 60);
      expect(data.totalSeats, 60);
      expect(data.days.length, 2);
      expect(data.busDays, 4);

      final plates = data.reservations
          .map((d) => '${d.data['busPlate']}')
          .toSet()
          .toList()
        ..sort();
      expect(plates.length, 2);
      expect(plates[0].contains('101'), isTrue);
      expect(plates[1].contains('202'), isTrue);
    });

    test('the two days are 28 and 29 October', () {
      final days = data.days;
      expect(days[0].month, 10);
      expect(days[0].day, 28);
      expect(days[1].month, 10);
      expect(days[1].day, 29);
      expect(days[0].year, days[1].year);
      // 32 + 28 = 60, which is what the Reports tab will show per day.
      expect(data.seatsOn(days[0]), 32);
      expect(data.seatsOn(days[1]), 28);
      expect(data.seatsOn(days[0]) + data.seatsOn(days[1]), 60);
    });

    test('every passenger boards in a Brooke\'s Point barangay', () {
      final froms = data.reservations
          .map((d) => '${d.data['fromBarangay']}')
          .toSet();

      for (final b in froms) {
        // The app's own geography is the judge, not a list I typed.
        expect(PalawanRoutes.municipalityOf[b], "Brooke's Point",
            reason: '"$b" is not a Brooke\'s Point barangay');
        expect(PalawanRoutes.barangaysByRoute[PalawanRoutes.ppcBataraza]!.contains(b) ||
            PalawanRoutes.barangaysByRoute[PalawanRoutes.ppcRizal]!.contains(b),
            isTrue,
            reason: '"$b" is not on a route the app knows');
      }
      expect(froms.length, greaterThanOrEqualTo(10),
          reason: 'the beta set should not all board at one stop');
    });

    test('nobody boards and alights at the same place', () {
      for (final d in data.reservations) {
        expect(d.data['fromBarangay'], isNot(d.data['toBarangay']),
            reason: '${d.id} has the same from and to');
      }
    });

    test('type mix is about 20% student / 10% senior / 2% PWD', () {
      final c = data.typeCounts;
      final total = data.totalSeats;

      expect(c['student'], 12); // 20.0 %
      expect(c['senior'], 6); // 10.0 %
      expect(c['pwd'], 1); // 1.7 % — "not exactly 2%" is fine
      expect(c['regular'], 41);
      expect(c.values.fold<int>(0, (a, b) => a + b), total);

      final studentShare = c['student']! / total;
      final seniorShare = c['senior']! / total;
      final pwdShare = c['pwd']! / total;
      expect(studentShare, closeTo(0.20, 0.05));
      expect(seniorShare, closeTo(0.10, 0.05));
      expect(pwdShare, closeTo(0.02, 0.03));
    });

    test('the money is the fare the app itself would charge', () {
      for (final d in data.reservations) {
        final from = '${d.data['fromBarangay']}';
        final to = '${d.data['toBarangay']}';
        final type = '${d.data['passengerType']}';
        final expected = FareService.fareBetweenBarangays(
          from: from,
          to: to,
          seats: 1,
          passengerType: type,
        );
        expect(expected, isNotNull, reason: '$from -> $to has no road distance');
        expect(d.data['fare'], closeTo(expected!.toDouble(), 0.01),
            reason: '${d.id} fare');
        expect(d.data['fare'] as double, greaterThan(0));

        final km = d.data['distanceKm'] as double;
        expect(km, greaterThan(0));
        expect(km, closeTo(FareService.distanceBetweenBarangays(from, to)!, 0.01));

        // Discounts really are applied: a student never pays the full fare.
        if (type != 'regular') {
          final full = FareService.fareBetweenBarangays(
            from: from,
            to: to,
            seats: 1,
            passengerType: 'regular',
          )!;
          expect(d.data['fare'] as double, lessThan(full));
        }
      }
    });

    test('seat numbers are unique inside each bus-day and fit the bus', () {
      final seen = <String, Set<String>>{};
      for (final d in data.reservations) {
        final t = DateTime.parse('${d.data['timestamp']}');
        final key = '${d.data['busId']}|${t.year}-${t.month}-${t.day}';
        final set = seen.putIfAbsent(key, () => <String>{});
        // ignore: avoid_dynamic_calls
        for (final s in (d.data['seatNumbers'] as List)) {
          expect(set.add('$s'), isTrue, reason: 'seat $s used twice on $key');
          final n = int.parse('$s');
          expect(n, inInclusiveRange(1, 60));
        }
      }
      expect(seen.length, 4);
    });

    test('the documents are clearly demo data, never cancelled', () {
      final ids = <String>{};
      for (final d in data.reservations) {
        expect(ids.add(d.id), isTrue, reason: 'duplicate id ${d.id}');
        expect(d.id.startsWith('beta-'), isTrue);
        expect('${d.data['passengerName']}'.startsWith('Beta Passenger'), isTrue);
        expect('${d.data['passengerUid']}'.startsWith('beta-passenger'), isTrue);
        expect(d.data['cancelled'], isFalse);
        expect(d.data['driverAccepted'], isTrue);
        expect(d.data['seed'], 'beta-2026-10');
      }
    });

    test('building twice gives the same ids, so seeding is idempotent', () {
      final a = buildDemoDataset().reservations.map((d) => d.id).toList();
      final b = buildDemoDataset().reservations.map((d) => d.id).toList();
      expect(a, b);
      expect(a.length, 60);
      expect(a.toSet().length, 60);
    });

    test('real bus documents can be plugged in without breaking the data', () {
      final data = buildDemoDataset(buses: const [
        DemoSeedBus(id: 'xK9doc101', plate: 'CEV 101', route: 'PPC → Bataraza'),
        DemoSeedBus(id: 'xK9doc202', plate: 'CEV 202', route: 'PPC → Bataraza'),
      ]);
      expect(data.totalSeats, 60);
      final busIds = data.reservations.map((d) => '${d.data['busId']}').toSet();
      expect(busIds, {'xK9doc101', 'xK9doc202'});
      final plates =
          data.reservations.map((d) => '${d.data['busPlate']}').toSet();
      expect(plates, {'CEV 101', 'CEV 202'});
    });

    test('the activity log says the data is a demo set', () {
      expect(data.logs.length, 2);
      for (final l in data.logs) {
        final action = '${l.data['action']}';
        expect(action.contains('Beta demo dataset loaded'), isTrue);
        // It must never look like a trip-start event, or the Reports tab would
        // take this time as a departure and show an invented one.
        final a = action.toLowerCase();
        expect(a.contains('departed'), isFalse);
        expect(a.contains('trip started'), isFalse);
        expect(a.contains('went live'), isFalse);
      }
    });
  });

  // =========================================================================
  // 3. The dataset as the admin Reports tab sees it
  // =========================================================================
  group('reports tab after seeding', () {
    test('60 passengers, 4 departures, correct split, dated in the past', () {
      final data = buildDemoDataset();
      final reservations = data.reservations
          .map((d) => ReservationModel.fromMap(Map<String, dynamic>.from(d.data)))
          .toList();
      final logs = data.logs
          .map((d) => Map<String, dynamic>.from(d.data))
          .toList();

      final report = buildReport(
        reservations: reservations,
        range: ReportRange.all,
        now: DateTime(2026, 11, 3, 10),
        activityLogs: logs,
      );

      expect(report.passengers, 60);
      expect(report.bookings, 60);
      expect(report.cancelled, 0);
      expect(report.departures, 4);
      expect(report.revenue, closeTo(data.revenue, 0.01));
      expect(report.byType['student'], 12);
      expect(report.byType['senior'], 6);
      expect(report.byType['pwd'], 1);
      expect(report.byType['regular'], 41);

      // Two departures per day, one per plate.
      final days = report.trips
          .map((t) => '${t.at.year}-${t.at.month}-${t.at.day}')
          .toSet();
      expect(days.length, 2);
      expect(report.trips.length, 4);
      expect(report.trips.map((t) => t.busPlate).toSet().length, 2);

      // The demo days are behind us, not today. On 3 Nov 2026 the "Today"
      // window is empty; 28 Oct is 6 days back, so it is just inside the
      // 7-day window; the 30-day window holds both days.
      final today = buildReport(
        reservations: reservations,
        range: ReportRange.today,
        now: DateTime(2026, 11, 3, 10),
      );
      final week = buildReport(
        reservations: reservations,
        range: ReportRange.week,
        now: DateTime(2026, 11, 3, 10),
      );
      final month = buildReport(
        reservations: reservations,
        range: ReportRange.month,
        now: DateTime(2026, 11, 3, 10),
      );
      expect(today.passengers, 0);
      expect(week.passengers, 60);
      expect(month.passengers, 60);
    });

    test('the CSV export carries the same 60', () {
      final data = buildDemoDataset();
      final report = buildReport(
        reservations: data.reservations
            .map((d) =>
                ReservationModel.fromMap(Map<String, dynamic>.from(d.data)))
            .toList(),
        range: ReportRange.all,
        now: DateTime(2026, 11, 3, 10),
      );
      final csv = reportToCsv(report);
      expect(csv.contains('date,regular,student,senior,pwd'), isTrue);
      expect(csv.contains('TOTAL,41,12,6,1,60,'), isTrue);
    });
  });
}
