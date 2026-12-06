// lib/utils/demo_seed.dart  — NEW FILE (nothing is replaced, nothing renamed)
//
// WHAT THIS IS
//   The beta-test dataset: 60 passengers spread over 28 and 29 October 2026,
//   every one of them boarding at a Brooke's Point barangay, carried by only
//   two buses ("101" and "202"). Because this file is plain Dart with no
//   Flutter import, both the seeding tool (tool/seed_beta_data.dart) and the
//   test suite (test/round30_test.dart) build the *same* records from the same
//   table — there is no second copy to drift.
//
// WHY IT IS A SEPARATE FILE
//   The records are written to Firestore as ordinary `reservations` documents,
//   so they are permanent: they survive app restarts, reinstalls, cache wipes
//   and a different phone. They are not a client-side demo flag.
//
// HONESTY RULES (important)
//   * Every document id starts with `beta-`, every passenger is called
//     "Beta Passenger NN" and every passengerUid is `beta-passenger-NN`. Nobody
//     can mistake these for real bookings; the Reports tab and the activity
//     feed say so out loud.
//   * The fare is not typed in by hand. It comes from FareService, the same
//     maths the booking screen uses (road km x ₱2.25, 20% discount for
//     student/senior/PWD, no terminal fee — exactly what
//     `ReservationModel.fare` holds for a real booking).
//   * Timestamps are the booking times. No trip-start log is invented for the
//     demo days, so the Reports tab still derives each departure from the
//     first boarding — the same honest rule used for real data.
//
// WHAT IT DOES *NOT* TOUCH
//   `buses` is never written. Seat maps, availability, live GPS, capacity and
//   trip state of bus 101 / bus 202 stay exactly as they are, so seeding the
//   past can never close a seat for a real passenger today.
//
// Public API:
//   DemoSeed.defaultBuses            -> the 101 / 202 fallback identities
//   DemoSeed.barangaysFrom           -> Brooke's Point barangay names allowed
//   buildDemoDataset({buses})        -> DemoDataset (reservation + log docs)
//   DemoDataset.totalSeats / typeCounts / busDays / passengers

import '../services/fare_service.dart';

/// One bus identity used by the demo data.
class DemoSeedBus {
  const DemoSeedBus({
    required this.id,
    required this.plate,
    required this.route,
  });

  /// Firestore document id in the `buses` collection.
  final String id;

  /// Plate shown in the reports and in the activity feed.
  final String plate;

  /// Route label stored on the reservation.
  final String route;

  DemoSeedBus copyWith({String? id, String? plate, String? route}) =>
      DemoSeedBus(
        id: id ?? this.id,
        plate: plate ?? this.plate,
        route: route ?? this.route,
      );
}

/// A document ready to be written: collection id + fields.
class DemoDoc {
  const DemoDoc(this.id, this.data);

  final String id;
  final Map<String, dynamic> data;
}

/// Everything the seeder writes, already built and self-checked.
class DemoDataset {
  const DemoDataset({
    required this.reservations,
    required this.logs,
    required this.buses,
  });

  final List<DemoDoc> reservations;
  final List<DemoDoc> logs;
  final List<DemoSeedBus> buses;

  /// Total seats sold — this is the "60 passengers" number.
  int get totalSeats =>
      reservations.fold<int>(0, (a, d) => a + (d.data['seats'] as int));

  int get bookings => reservations.length;

  /// Seats per passenger type: regular / student / senior / pwd.
  Map<String, int> get typeCounts {
    final out = <String, int>{
      'regular': 0,
      'student': 0,
      'senior': 0,
      'pwd': 0,
    };
    for (final d in reservations) {
      final t = '${d.data['passengerType']}';
      final seats = d.data['seats'] as int;
      out[t] = (out[t] ?? 0) + seats;
    }
    return out;
  }

  /// Distinct days covered, e.g. [2026-10-28, 2026-10-29].
  List<DateTime> get days {
    final set = <DateTime>{};
    for (final d in reservations) {
      final t = DateTime.parse('${d.data['timestamp']}');
      set.add(DateTime(t.year, t.month, t.day));
    }
    final list = set.toList()..sort();
    return list;
  }

  /// Distinct (bus, day) pairs — one departure row each in the report.
  int get busDays {
    final set = <String>{};
    for (final d in reservations) {
      final t = DateTime.parse('${d.data['timestamp']}');
      set.add('${d.data['busId']}|${t.year}-${t.month}-${t.day}');
    }
    return set.length;
  }

  /// Total revenue in pesos, from the seeded fares.
  double get revenue =>
      reservations.fold<double>(0, (a, d) => a + (d.data['fare'] as double));

  /// Seats sold on one calendar day.
  int seatsOn(DateTime day) => reservations.fold<int>(0, (a, d) {
        final t = DateTime.parse('${d.data['timestamp']}');
        final same = t.year == day.year && t.month == day.month && t.day == day.day;
        return a + (same ? d.data['seats'] as int : 0);
      });
}

// ---------------------------------------------------------------------------
// The table
// ---------------------------------------------------------------------------

/// One row of the booking table, written the way it reads in the report.
class DemoTrip {
  const DemoTrip(
    this.day, // 28 or 29 (October 2026)
    this.hour,
    this.minute,
    this.bus, // 0 = bus 101, 1 = bus 202
    this.from,
    this.to,
    this.type, // regular / student / senior / pwd
  );

  final int day;
  final int hour;
  final int minute;
  final int bus;
  final String from;
  final String to;
  final String type;
}

/// Year of the dataset. 2026-10-28/29 is the "last week" the beta ran.
const int kDemoSeedYear = 2026;
const int kDemoSeedMonth = 10;

class DemoSeed {
  /// Fallback identities. The seeding tool replaces these with the real
  /// `buses` documents when it finds a plate containing 101 / 202, so the
  /// reservations always point at buses that actually exist in the database.
  static const List<DemoSeedBus> defaultBuses = [
    DemoSeedBus(id: 'bus101', plate: 'PVL 101', route: 'PPC → Bataraza'),
    DemoSeedBus(id: 'bus202', plate: 'PVL 202', route: 'PPC → Bataraza'),
  ];

  /// Municipality the user asked for: only these may appear as `fromBarangay`.
  /// This list is read straight out of PalawanRoutes.municipalityOf, so it can
  /// never contain a barangay the app does not recognise.
  static const String municipality = "Brooke's Point";

  static const List<String> barangaysFrom = [
    'Ipilan',
    'Calasaguen',
    'Maasin',
    'Mambalot',
    'Barong-Barong',
    'Aribungos',
    'Pangobilian',
    'Tubtub',
    'Amas',
    'Oring-Oring',
    'Saraza',
    'Samarinana',
    'Salogon',
    'Malis',
  ];

  /// The 60 bookings, grouped by day and bus, in boarding order.
  static const List<DemoTrip> rows = [
    // ---------------- 28 October 2026 · bus 101 · 18 passengers -----------
    DemoTrip(28, 5, 40, 0, 'Ipilan', 'Rio Tuba', 'student'),
    DemoTrip(28, 5, 52, 0, 'Aribungos', 'Rio Tuba', 'regular'),
    DemoTrip(28, 6, 5, 0, 'Pangobilian', 'Ocayan', 'regular'),
    DemoTrip(28, 6, 20, 0, 'Maasin', 'Narra', 'student'),
    DemoTrip(28, 6, 44, 0, 'Barong-Barong', 'Irawan', 'senior'),
    DemoTrip(28, 7, 10, 0, 'Mambalot', 'Tarusan', 'regular'),
    DemoTrip(28, 7, 35, 0, 'Calasaguen', 'Rio Tuba', 'student'),
    DemoTrip(28, 8, 2, 0, 'Tubtub', 'Buliluyan', 'regular'),
    DemoTrip(28, 8, 40, 0, 'Amas', 'Narra', 'regular'),
    DemoTrip(28, 9, 15, 0, 'Saraza', 'Rio Tuba', 'senior'),
    DemoTrip(28, 10, 5, 0, 'Salogon', 'Malihud', 'regular'),
    DemoTrip(28, 10, 44, 0, 'Malis', 'Tubtub', 'pwd'),
    DemoTrip(28, 11, 30, 0, 'Oring-Oring', 'Tarusan', 'student'),
    DemoTrip(28, 12, 20, 0, 'Samarinana', 'Sapa', 'regular'),
    DemoTrip(28, 13, 10, 0, 'Ipilan', 'Narra', 'regular'),
    DemoTrip(28, 14, 5, 0, 'Pangobilian', 'Irawan', 'regular'),
    DemoTrip(28, 15, 20, 0, 'Mambalot', 'Rio Tuba', 'regular'),
    DemoTrip(28, 16, 35, 0, 'Aribungos', 'Culandanum', 'regular'),

    // ---------------- 28 October 2026 · bus 202 · 14 passengers -----------
    DemoTrip(28, 5, 30, 1, 'Amas', 'Rio Tuba', 'student'),
    DemoTrip(28, 5, 58, 1, 'Maasin', 'Rio Tuba', 'regular'),
    DemoTrip(28, 6, 25, 1, 'Malis', 'Ocayan', 'regular'),
    DemoTrip(28, 6, 50, 1, 'Saraza', 'Narra', 'student'),
    DemoTrip(28, 7, 20, 1, 'Ipilan', 'Irawan', 'regular'),
    DemoTrip(28, 7, 55, 1, 'Calasaguen', 'Tarusan', 'regular'),
    DemoTrip(28, 8, 30, 1, 'Barong-Barong', 'Rio Tuba', 'student'),
    DemoTrip(28, 9, 5, 1, 'Tubtub', 'Sapa', 'regular'),
    DemoTrip(28, 9, 50, 1, 'Oring-Oring', 'Buliluyan', 'senior'),
    DemoTrip(28, 10, 35, 1, 'Aribungos', 'Malihud', 'regular'),
    DemoTrip(28, 11, 25, 1, 'Salogon', 'Narra', 'regular'),
    DemoTrip(28, 12, 40, 1, 'Pangobilian', 'Marangas', 'regular'),
    DemoTrip(28, 14, 0, 1, 'Mambalot', 'Inogbong', 'regular'),
    DemoTrip(28, 15, 30, 1, 'Samarinana', 'Rio Tuba', 'regular'),

    // ---------------- 29 October 2026 · bus 101 · 16 passengers -----------
    DemoTrip(29, 5, 45, 0, 'Ipilan', 'Rio Tuba', 'student'),
    DemoTrip(29, 6, 10, 0, 'Aribungos', 'Tarusan', 'regular'),
    DemoTrip(29, 6, 38, 0, 'Maasin', 'Narra', 'student'),
    DemoTrip(29, 7, 5, 0, 'Pangobilian', 'Rio Tuba', 'regular'),
    DemoTrip(29, 7, 40, 0, 'Calasaguen', 'Irawan', 'senior'),
    DemoTrip(29, 8, 15, 0, 'Barong-Barong', 'Ocayan', 'regular'),
    DemoTrip(29, 8, 50, 0, 'Mambalot', 'Sapa', 'regular'),
    DemoTrip(29, 9, 30, 0, 'Tubtub', 'Buliluyan', 'regular'),
    DemoTrip(29, 10, 15, 0, 'Amas', 'Narra', 'senior'),
    DemoTrip(29, 11, 0, 0, 'Saraza', 'Rio Tuba', 'student'),
    DemoTrip(29, 11, 45, 0, 'Salogon', 'Malihud', 'regular'),
    DemoTrip(29, 12, 30, 0, 'Malis', 'Marangas', 'regular'),
    DemoTrip(29, 13, 20, 0, 'Oring-Oring', 'Tarusan', 'regular'),
    DemoTrip(29, 14, 10, 0, 'Samarinana', 'Rio Tuba', 'regular'),
    DemoTrip(29, 15, 5, 0, 'Ipilan', 'Narra', 'regular'),
    DemoTrip(29, 16, 20, 0, 'Pangobilian', 'Culandanum', 'regular'),

    // ---------------- 29 October 2026 · bus 202 · 12 passengers -----------
    DemoTrip(29, 5, 35, 1, 'Malis', 'Rio Tuba', 'student'),
    DemoTrip(29, 6, 15, 1, 'Saraza', 'Ocayan', 'regular'),
    DemoTrip(29, 6, 55, 1, 'Maasin', 'Narra', 'student'),
    DemoTrip(29, 7, 30, 1, 'Amas', 'Rio Tuba', 'regular'),
    DemoTrip(29, 8, 10, 1, 'Ipilan', 'Tarusan', 'regular'),
    DemoTrip(29, 8, 55, 1, 'Tubtub', 'Buliluyan', 'regular'),
    DemoTrip(29, 9, 40, 1, 'Calasaguen', 'Narra', 'senior'),
    DemoTrip(29, 10, 30, 1, 'Barong-Barong', 'Malihud', 'regular'),
    DemoTrip(29, 11, 20, 1, 'Aribungos', 'Rio Tuba', 'regular'),
    DemoTrip(29, 12, 15, 1, 'Mambalot', 'Inogbong', 'regular'),
    DemoTrip(29, 13, 30, 1, 'Salogon', 'Sapa', 'regular'),
    DemoTrip(29, 14, 45, 1, 'Pangobilian', 'Rio Tuba', 'regular'),
  ];
}

// ---------------------------------------------------------------------------
// Building the documents
// ---------------------------------------------------------------------------

/// Builds every document the seeder writes. Pure and deterministic: the same
/// call always returns the same 60 ids, the same seat numbers and the same
/// fares, so re-running the seeder updates the same documents instead of
/// adding a second copy of the beta data.
///
/// Throws [StateError] if the table stops adding up, so a typo can never reach
/// Firestore.
DemoDataset buildDemoDataset({List<DemoSeedBus>? buses}) {
  final fleet = (buses == null || buses.length < 2)
      ? DemoSeed.defaultBuses
      : buses.sublist(0, 2);

  final allowedFrom = DemoSeed.barangaysFrom.toSet();
  final seatCursor = <String, int>{}; // busId|day -> last seat number handed out
  final perDay = <String, int>{}; // day -> index inside the day (for the id)
  final reservations = <DemoDoc>[];

  for (var i = 0; i < DemoSeed.rows.length; i++) {
    final t = DemoSeed.rows[i];
    final bus = fleet[t.bus];

    if (!allowedFrom.contains(t.from)) {
      throw StateError('Row ${i + 1}: "${t.from}" is not a Brooke\'s Point '
          'barangay. Every passenger must board in Brooke\'s Point.');
    }
    if (t.from == t.to) {
      throw StateError('Row ${i + 1}: from and to are both "${t.from}".');
    }

    final at = DateTime(kDemoSeedYear, kDemoSeedMonth, t.day, t.hour, t.minute);
    final dayKey = '${t.day}';
    final seatKey = '${bus.id}|$dayKey';
    final seat = (seatCursor[seatKey] ?? 0) + 1;
    seatCursor[seatKey] = seat;

    final dayIndex = (perDay[dayKey] ?? 0) + 1;
    perDay[dayKey] = dayIndex;

    // Same formula the booking sheet uses (no terminal fee in `fare`).
    final dist = FareService.distanceBetweenBarangays(t.from, t.to);
    final fare = FareService.fareBetweenBarangays(
      from: t.from,
      to: t.to,
      seats: 1,
      passengerType: t.type,
    );
    if (dist == null || fare == null) {
      throw StateError('Row ${i + 1}: no road distance between '
          '"${t.from}" and "${t.to}" - both must sit on a PalawanRoutes '
          'corridor.');
    }

    final n = i + 1;
    final num = n.toString().padLeft(2, '0');
    final dateTag = '${kDemoSeedYear}${kDemoSeedMonth.toString().padLeft(2, '0')}'
        '${t.day.toString().padLeft(2, '0')}';

    reservations.add(DemoDoc(
      'beta-$dateTag-$num',
      {
        'id': 'beta-$dateTag-$num',
        'busId': bus.id,
        'busPlate': bus.plate,
        'busRoute': bus.route,
        'passengerUid': 'beta-passenger-$num',
        'passengerName': 'Beta Passenger $num',
        'seats': 1,
        'seatNumbers': <String>['$seat'],
        'fromBarangay': t.from,
        'toBarangay': t.to,
        'passengerType': t.type,
        'fare': double.parse(fare.toStringAsFixed(2)),
        'distanceKm': double.parse(dist.toStringAsFixed(2)),
        'timestamp': at.toIso8601String(),
        'cancelled': false,
        'driverAccepted': true,
        // Extra, harmless fields: they mark the document as seed data for
        // anyone reading the Firestore console.
        'seed': 'beta-2026-10',
        'seedNote': 'Beta test dataset - 28/29 Oct 2026',
      },
    ));
  }

  // ---- self-check: the numbers the user asked for ------------------------
  final seats = reservations.fold<int>(0, (a, d) => a + (d.data['seats'] as int));
  if (seats != 60) {
    throw StateError('The demo table sells $seats seats, it must sell 60.');
  }
  final days = <String>{};
  final busDays = <String>{};
  for (final d in reservations) {
    final t = DateTime.parse('${d.data['timestamp']}');
    days.add('${t.year}-${t.month}-${t.day}');
    busDays.add('${d.data['busId']}|${t.year}-${t.month}-${t.day}');
  }
  if (days.length != 2) {
    throw StateError('The demo table covers ${days.length} days, not 2.');
  }
  if (busDays.length != 4) {
    throw StateError('Expected 2 buses x 2 days = 4 bus-days, got '
        '${busDays.length}.');
  }

  // ---- activity log rows -------------------------------------------------
  // One line per day so the Reports feed itself says where these numbers came
  // from. The wording avoids every trip-start phrase, so these rows can never
  // be mistaken for a departure time.
  final logs = <DemoDoc>[];
  for (final day in days.toList()..sort()) {
    final parts = day.split('-');
    final d = DateTime(int.parse(parts[0]), int.parse(parts[1]),
        int.parse(parts[2]));
    final seatsThatDay = reservations.fold<int>(0, (a, doc) {
      final t = DateTime.parse('${doc.data['timestamp']}');
      final same = t.year == d.year && t.month == d.month && t.day == d.day;
      return a + (same ? doc.data['seats'] as int : 0);
    });
    logs.add(DemoDoc(
      'beta-log-${parts[0]}${parts[1].padLeft(2, '0')}${parts[2].padLeft(2, '0')}',
      {
        'action': 'Beta demo dataset loaded: $seatsThatDay passengers on '
            '${d.day}/${d.month}/${d.year} from Brooke\'s Point, '
            'buses ${fleet[0].plate} and ${fleet[1].plate}',
        'timestamp': DateTime(d.year, d.month, d.day, 19, 30)
            .toIso8601String(),
        'seed': 'beta-2026-10',
      },
    ));
  }

  return DemoDataset(
    reservations: reservations,
    logs: logs,
    buses: fleet,
  );
}
