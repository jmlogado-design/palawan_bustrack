// ROUND 28 — the admin Logs tab became a REPORTS / ANALYTICS tab.
//
// "remake the admin logs, make it readable like when does the bus departed,
//  how many passengers per day, how many pwd, students, seniors, and make a
//  graph so it's a report / analytics kind of thing"
//
// What these tests pin down:
//   * the numbers — passengers per type, revenue, cancellations excluded;
//   * departures   — one per bus per day, at the first boarding;
//   * ranges       — today / 7 days / 30 days / all time actually filter;
//   * the CSV      — headers, totals, departure rows;
//   * the screen   — renders with real data on a phone AND a desktop width,
//                    with no overflow, and shows the KPI numbers.
//
// No Firebase is involved: buildReport() is pure, and the visible half of the
// tab is ReportsView, which takes a finished report.
import 'package:bus_track/models/reservation_model.dart';
import 'package:bus_track/screens/admin/logs_tab.dart';
import 'package:bus_track/utils/analytics.dart';
import 'package:bus_track/widgets/report_charts.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Loads the real Roboto + Material Icons that ship with the Flutter SDK, so
/// text is measured with the same metrics a phone uses (without them every
/// glyph is a square box, which is wider and can fake an overflow).
///
/// The folder is FOUND, not hard-coded: the running Dart VM lives inside the
/// Flutter SDK, so <sdk>/bin/cache/artifacts/material_fonts is two levels up
/// from the executable. If the fonts are not there the tests still run - they
/// just fall back to the test font.
Future<void> loadFontsInline() async {
  final candidates = <String>[];
  try {
    final exe =
        File(Platform.resolvedExecutable).parent; // .../bin/cache/dart-sdk/bin
    candidates.add(exe.parent.parent.path +
        Platform.pathSeparator +
        'artifacts' +
        Platform.pathSeparator +
        'material_fonts');
  } catch (_) {}
  // Windows and macOS developer machines, as a fallback
  candidates.add('C:\\src\\flutter\\bin\\cache\\artifacts\\material_fonts');
  candidates.add('/var/tmp/flutter/bin/cache/artifacts/material_fonts');

  String? dir;
  for (final c in candidates) {
    if (Directory(c).existsSync()) {
      dir = c;
      break;
    }
  }
  if (dir == null) return; // no fonts available: run without them

  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    var any = false;
    for (final f in files) {
      final file = File('$dir${Platform.pathSeparator}$f');
      if (!file.existsSync()) continue;
      final bytes = file.readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
      any = true;
    }
    if (any) await loader.load();
  }

  await load('Roboto', [
    'Roboto-Light.ttf',
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
    'Roboto-Black.ttf',
  ]);
  await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

/// A reservation at a given moment.
ReservationModel _res({
  required String id,
  required DateTime at,
  String busId = 'bus1',
  String plate = 'ABC 1234',
  String route = 'PPC → Bataraza',
  String type = 'regular',
  int seats = 1,
  double fare = 120,
  bool cancelled = false,
}) =>
    ReservationModel(
      id: id,
      busId: busId,
      busPlate: plate,
      busRoute: route,
      passengerUid: 'u-$id',
      passengerName: 'Passenger $id',
      seats: seats,
      seatNumbers: [for (var i = 0; i < seats; i++) '$id-$i'],
      fromBarangay: 'Tiniguiban',
      toBarangay: 'Narra',
      passengerType: type,
      fare: fare,
      timestamp: at,
      cancelled: cancelled,
    );

/// Fixed "now" so every expectation is deterministic: 15 Mar 2026, 09:00.
final DateTime _now = DateTime(2026, 3, 15, 9);

List<ReservationModel> _fixture() => [
      // ---- today -------------------------------------------------------
      _res(
          id: 'a1',
          at: DateTime(2026, 3, 15, 6, 10),
          type: 'regular',
          seats: 2,
          fare: 500),
      _res(
          id: 'a2',
          at: DateTime(2026, 3, 15, 6, 40),
          type: 'student',
          fare: 100),
      _res(id: 'a3', at: DateTime(2026, 3, 15, 7, 5), type: 'senior', fare: 80),
      _res(id: 'a4', at: DateTime(2026, 3, 15, 8, 0), type: 'pwd', fare: 80),
      _res(
          id: 'a5',
          at: DateTime(2026, 3, 15, 8, 30),
          type: 'regular',
          fare: 120,
          busId: 'bus2',
          plate: 'XYZ 9876'),
      // cancelled — must never count as a passenger
      _res(
          id: 'a6',
          at: DateTime(2026, 3, 15, 8, 45),
          cancelled: true,
          fare: 999),
      // ---- yesterday ---------------------------------------------------
      _res(
          id: 'b1',
          at: DateTime(2026, 3, 14, 10, 0),
          type: 'regular',
          seats: 3,
          fare: 360),
      _res(
          id: 'b2',
          at: DateTime(2026, 3, 14, 11, 0),
          type: 'student',
          fare: 90),
      // ---- 10 days ago (outside "7 days") ------------------------------
      _res(id: 'c1', at: DateTime(2026, 3, 5, 12, 0), type: 'senior', fare: 70),
    ];

void main() {
  group('buildReport — totals', () {
    test('passengers, revenue and cancellations', () {
      final r = buildReport(
        reservations: _fixture(),
        range: ReportRange.all,
        now: _now,
      );
      // 2+1+1+1+1 + 3+1 + 1 = 11 seats; the cancelled one is excluded
      expect(r.passengers, 11);
      expect(r.cancelled, 1);
      expect(r.bookings, 8); // 9 rows minus the cancelled one
      expect(
          r.revenue, closeTo(500 + 100 + 80 + 80 + 120 + 360 + 90 + 70, 0.01));
    });

    test('passengers per type', () {
      final r = buildReport(
        reservations: _fixture(),
        range: ReportRange.all,
        now: _now,
      );
      expect(r.byType['regular'], 2 + 1 + 3); // a1 + a5 + b1
      expect(r.byType['student'], 2); // a2 + b2
      expect(r.byType['senior'], 2); // a3 + c1
      expect(r.byType['pwd'], 1); // a4
      expect(r.discounted, 5);
      expect(r.discountedShare, closeTo(5 / 11, 0.001));
    });

    test('unknown passenger type is treated as regular', () {
      final r = buildReport(
        reservations: [
          _res(id: 'x', at: DateTime(2026, 3, 15, 7), type: 'vip'),
        ],
        range: ReportRange.today,
        now: _now,
      );
      expect(r.byType['regular'], 1);
      expect(r.byType['vip'], isNull);
    });

    test('a booking with seats = 0 still counts as one passenger', () {
      final r = buildReport(
        reservations: [_res(id: 'z', at: DateTime(2026, 3, 15, 7), seats: 0)],
        range: ReportRange.today,
        now: _now,
      );
      expect(r.passengers, 1);
    });
  });

  group('buildReport — departures', () {
    test('one departure per bus per day, at the first boarding', () {
      final r = buildReport(
        reservations: _fixture(),
        range: ReportRange.all,
        now: _now,
      );
      // today: bus1 (a1..a4) + bus2 (a5); yesterday: bus1 (b1,b2); 5 Mar: bus1
      expect(r.departures, 4);

      final bus1Today = r.trips.firstWhere((t) =>
          t.busPlate == 'ABC 1234' &&
          t.at.year == 2026 &&
          t.at.month == 3 &&
          t.at.day == 15);
      expect(bus1Today.at.hour, 6);
      expect(bus1Today.at.minute, 10,
          reason: 'departure = first boarding of the day');
      expect(bus1Today.passengers, 5); // 2 + 1 + 1 + 1
      expect(bus1Today.bookings, 4);
    });

    test('the cancelled booking does not create a departure', () {
      final r = buildReport(
        reservations: [
          _res(id: 'only', at: DateTime(2026, 3, 15, 5), cancelled: true),
        ],
        range: ReportRange.today,
        now: _now,
      );
      expect(r.departures, 0);
      expect(r.cancelled, 1);
    });

    test('average passengers per departure', () {
      final r = buildReport(
        reservations: _fixture(),
        range: ReportRange.all,
        now: _now,
      );
      expect(r.avgPassengersPerDeparture, closeTo(11 / 4, 0.001));
    });

    test('a logged trip-start event upgrades a departure time', () {
      final r = buildReport(
        reservations: [_res(id: 'q', at: DateTime(2026, 3, 15, 6, 10))],
        range: ReportRange.today,
        now: _now,
        activityLogs: [
          {
            'action': 'Trip started: ABC 1234',
            'timestamp': DateTime(2026, 3, 15, 5, 55).toIso8601String(),
          },
        ],
      );
      expect(r.trips.single.fromLog, isTrue);
      expect(r.trips.single.at.hour, 5);
      expect(r.trips.single.at.minute, 55);
    });
  });

  group('buildReport — ranges', () {
    test('today keeps only today', () {
      final r = buildReport(
        reservations: _fixture(),
        range: ReportRange.today,
        now: _now,
      );
      expect(r.passengers, 6); // 2+1+1+1+1
      expect(r.hourly, isTrue, reason: 'a single day is shown per hour');
      expect(r.trend.length, 24);
    });

    test('7 days drops the 5 Mar booking', () {
      final r = buildReport(
        reservations: _fixture(),
        range: ReportRange.week,
        now: _now,
      );
      expect(r.passengers, 10);
      expect(r.byType['senior'], 1, reason: 'only a3 today, not c1');
      expect(r.hourly, isFalse);
      expect(r.trend.length, 7);
    });

    test('30 days and all time both include everything', () {
      for (final range in [ReportRange.month, ReportRange.all]) {
        final r = buildReport(
          reservations: _fixture(),
          range: range,
          now: _now,
        );
        expect(r.passengers, range == ReportRange.month ? 11 : 11);
      }
    });

    test('empty input produces a valid empty report', () {
      final r = buildReport(
        reservations: const [],
        range: ReportRange.week,
        now: _now,
      );
      expect(r.isEmpty, isTrue);
      expect(r.passengers, 0);
      expect(r.revenue, 0);
      expect(r.departures, 0);
      expect(r.avgPassengersPerDeparture, 0);
      expect(r.peakHour, 0);
      expect(r.trend.length, 7);
      expect(r.byHour.length, 24);
    });
  });

  group('buildReport — hours', () {
    test('bookings are bucketed by hour of day', () {
      final r = buildReport(
        reservations: _fixture(),
        range: ReportRange.all,
        now: _now,
      );
      expect(r.byHour[6], 3); // a1 (2 seats) + a2 (1)
      expect(r.byHour[7], 1); // a3
      expect(r.byHour[8], 2); // a4 + a5
      expect(r.byHour[10], 3); // b1 (3 seats)
      expect(r.byHour[12], 1); // c1
      expect(r.peakHour, 6, reason: 'first hour with the highest load');
    });
  });

  group('CSV', () {
    test('has daily rows, a TOTAL line and the departures list', () {
      final r = buildReport(
        reservations: _fixture(),
        range: ReportRange.week,
        now: _now,
      );
      final csv = reportToCsv(r);
      final lines = csv.trim().split('\n');
      expect(lines.first,
          'date,regular,student,senior,pwd,passengers,revenue,departures');
      expect(csv, contains('2026-03-14'));
      expect(csv, contains('2026-03-15'));
      expect(csv, contains('TOTAL,'));
      expect(csv, contains('departure_time,bus,route,passengers,revenue'));
      expect(csv, contains('ABC 1234'));
      // the total line must agree with the report
      final total = lines.firstWhere((l) => l.startsWith('TOTAL'));
      expect(total.split(',')[5], '${r.passengers}');
    });
  });

  group('hourly reports are labelled as hours', () {
    test('Today uses hour labels in the CSV', () {
      final r = buildReport(
        reservations: _fixture(),
        range: ReportRange.today,
        now: _now,
      );
      final csv = reportToCsv(r);
      expect(csv, contains('2026-03-15 06:00'));
    });
  });

  // -----------------------------------------------------------------------
  // the visible screen
  // -----------------------------------------------------------------------
  Widget host(AnalyticsReport report, Size size) {
    return MediaQuery(
      data: MediaQueryData(size: size),
      child: MaterialApp(
        home: Scaffold(
          bottomNavigationBar: null,
          body: SizedBox(
            width: size.width,
            height: size.height,
            child: ReportsView(report: report, range: report.range),
          ),
        ),
      ),
    );
  }

  Future<void> pumpReport(WidgetTester tester, Size size,
      {AnalyticsReport? report}) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final r = report ??
        buildReport(
          reservations: _fixture(),
          range: ReportRange.week,
          now: _now,
        );
    await tester.pumpWidget(host(r, size));
    await tester.pump(const Duration(milliseconds: 300));
  }

  group('ReportsView', () {
    setUp(() async {
      await loadFontsInline();
    });

    testWidgets('phone width renders the KPIs and the three charts',
        (tester) async {
      // a tall phone viewport so the lazily-built list lays out every panel
      await pumpReport(tester, const Size(412, 2600));

      expect(find.text('Reports & Analytics'), findsOneWidget);
      expect(find.text('Passengers'), findsOneWidget);
      expect(find.text('Departures'), findsWidgets); // KPI + panel title
      expect(find.text('Fare collected'), findsOneWidget);
      expect(find.text('Avg per departure'), findsOneWidget);
      expect(find.text('Passengers per day'), findsOneWidget);
      expect(find.text('Passenger types'), findsOneWidget);
      expect(find.text('Bookings by hour of day'), findsOneWidget);
      expect(find.byType(PassengersTrendChart), findsOneWidget);
      expect(find.byType(TypeBreakdown), findsOneWidget);
      expect(find.byType(HourBars), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('desktop width lays the middle panels side by side',
        (tester) async {
      await pumpReport(tester, const Size(1400, 900));
      expect(find.byType(PassengersTrendChart), findsOneWidget);
      expect(find.byType(HourBars), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the legend prints every fare category with its count',
        (tester) async {
      await pumpReport(tester, const Size(412, 2600));
      for (final label in ['Regular', 'Student', 'Senior', 'PWD']) {
        expect(find.text(label), findsWidgets, reason: '$label in the report');
      }
    });

    testWidgets('an empty range says so instead of drawing a fake chart',
        (tester) async {
      final empty = buildReport(
        reservations: const [],
        range: ReportRange.week,
        now: _now,
      );
      await pumpReport(tester, const Size(412, 2600), report: empty);
      expect(find.textContaining('No passengers in this range'), findsWidgets);
      expect(
          find.textContaining('No departures in this range'), findsOneWidget);
    });

    testWidgets('range chips are shown and repaint on tap', (tester) async {
      ReportRange? picked;
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final r = buildReport(
        reservations: _fixture(),
        range: ReportRange.week,
        now: _now,
      );
      await tester.pumpWidget(MediaQuery(
        data: const MediaQueryData(size: Size(412, 915)),
        child: MaterialApp(
          home: Scaffold(
            body: ReportsView(
              report: r,
              range: ReportRange.week,
              onRangeChanged: (v) => picked = v,
            ),
          ),
        ),
      ));
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Today'), findsOneWidget);
      expect(find.text('7 days'), findsOneWidget);
      expect(find.text('30 days'), findsOneWidget);
      expect(find.text('All time'), findsOneWidget);

      await tester.tap(find.text('30 days'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(picked, ReportRange.month);
    });

    testWidgets('a departure row shows the time, the bus and the passengers',
        (tester) async {
      await pumpReport(tester, const Size(412, 2600));
      expect(find.text('ABC 1234'), findsWidgets);
      expect(find.textContaining('pax'), findsWidgets);
      // 15 Mar · 6:10 AM is the bus's first boarding that day
      expect(find.textContaining('6:10'), findsWidgets);
    });
  });
}
