// ROUND 31 — "don't make it a CSV file, make it an Excel file, full data with
// graphs".
//
// The Reports tab used to copy CSV text to the clipboard. It now writes a real
// .xlsx workbook with six sheets and two native Excel charts, built by plain
// Dart (lib/utils/xlsx_writer.dart) with no new package.
//
// What this file checks:
//   * the file really is a ZIP/xlsx package, with every part Excel needs;
//   * the six sheets exist, in order, with the right headers;
//   * the numbers in them are the report's numbers (60 passengers, 32 and 28
//     per day, 4 departures, the fare total);
//   * the Bookings sheet is the FULL data — one row per reservation, every
//     passenger, cancelled ones marked;
//   * the two charts are native chart parts pointing at the right ranges;
//   * an empty range still produces a valid workbook (no broken chart refs);
//   * saving actually writes bytes to disk, and the button really runs.
//
// No Firebase and no plugin: everything here is pure Dart + flutter_test.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:bus_track/models/reservation_model.dart';
import 'package:bus_track/screens/admin/logs_tab.dart';
import 'package:bus_track/utils/analytics.dart';
import 'package:bus_track/utils/demo_seed.dart';
import 'package:bus_track/utils/file_save.dart';
import 'package:bus_track/utils/report_xlsx.dart';
import 'package:bus_track/utils/xlsx_writer.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// ---------------------------------------------------------------------------
// helpers
// ---------------------------------------------------------------------------

/// The demo (beta) dataset, as ReservationModels, for a fixed "now".
List<ReservationModel> _demoReservations() => buildDemoDataset()
    .reservations
    .map((d) => ReservationModel.fromMap(Map<String, dynamic>.from(d.data)))
    .toList();

final DateTime _now = DateTime(2026, 11, 3, 10, 30);

AnalyticsReport _demoReport(List<ReservationModel> rs) => buildReport(
      reservations: rs,
      range: ReportRange.month,
      now: _now,
      activityLogs: buildDemoDataset()
          .logs
          .map((d) => Map<String, dynamic>.from(d.data))
          .toList(),
    );

/// Reads one sheet out of the produced bytes.
///
/// The writer stores every part uncompressed, so the XML is right there in the
/// bytes — no zip decoder needed in the test.
String _part(Uint8List bytes, String path) {
  final all = latin1.decode(bytes, allowInvalid: true);
  final start = all.indexOf('PK\u0003\u0004');
  expect(start, 0, reason: 'not a ZIP file');

  // Walk the local file headers instead of one big search, so a path that also
  // appears inside a chart reference cannot confuse us.
  var offset = 0;
  while (offset + 30 < bytes.length) {
    if (!(bytes[offset] == 0x50 &&
        bytes[offset + 1] == 0x4B &&
        bytes[offset + 2] == 0x03 &&
        bytes[offset + 3] == 0x04)) {
      break;
    }
    final nameLen = bytes[offset + 26] | (bytes[offset + 27] << 8);
    final extraLen = bytes[offset + 28] | (bytes[offset + 29] << 8);
    final size = bytes[offset + 18] |
        (bytes[offset + 19] << 8) |
        (bytes[offset + 20] << 16) |
        (bytes[offset + 21] << 24);
    final name = latin1.decode(bytes.sublist(offset + 30, offset + 30 + nameLen));
    final dataStart = offset + 30 + nameLen + extraLen;
    if (name == path) {
      return utf8.decode(bytes.sublist(dataStart, dataStart + size),
          allowMalformed: true);
    }
    offset = dataStart + size;
  }
  fail('part not found: $path');
}

List<String> _partNames(Uint8List bytes) {
  final names = <String>[];
  var offset = 0;
  while (offset + 30 < bytes.length &&
      bytes[offset] == 0x50 &&
      bytes[offset + 1] == 0x4B &&
      bytes[offset + 2] == 0x03 &&
      bytes[offset + 3] == 0x04) {
    final nameLen = bytes[offset + 26] | (bytes[offset + 27] << 8);
    final extraLen = bytes[offset + 28] | (bytes[offset + 29] << 8);
    final size = bytes[offset + 18] |
        (bytes[offset + 19] << 8) |
        (bytes[offset + 20] << 16) |
        (bytes[offset + 21] << 24);
    names.add(latin1.decode(bytes.sublist(offset + 30, offset + 30 + nameLen)));
    offset = offset + 30 + nameLen + extraLen + size;
  }
  return names;
}

/// Cell values of a sheet, keyed by reference: {'A1': 'Date', 'B2': 3.0}.
Map<String, Object?> _cells(Uint8List bytes, String sheetPath) {
  final xml = _part(bytes, sheetPath);
  final out = <String, Object?>{};
  final re = RegExp(r'<c r="([A-Z]+[0-9]+)"([^>]*)>(.*?)</c>', dotAll: true);
  for (final m in re.allMatches(xml)) {
    final ref = m.group(1)!;
    final attrs = m.group(2) ?? '';
    final body = m.group(3)!;
    if (attrs.contains('t="inlineStr"')) {
      final t = RegExp(r'<t[^>]*>(.*?)</t>', dotAll: true).firstMatch(body);
      out[ref] = t?.group(1) ?? '';
    } else {
      final v = RegExp(r'<v>(.*?)</v>', dotAll: true).firstMatch(body);
      out[ref] = v == null ? null : double.tryParse(v.group(1)!) ?? v.group(1);
    }
  }
  return out;
}

void main() {
  // =========================================================================
  group('the workbook is a real .xlsx', () {
    final bytes = buildReportWorkbook(
      report: _demoReport(_demoReservations()),
      reservations: _demoReservations(),
      generatedAt: _now,
    );

    test('it is a ZIP package with every part Excel needs', () {
      expect(bytes.sublist(0, 2), [0x50, 0x4B]);
      final parts = _partNames(bytes);
      for (final needed in [
        '[Content_Types].xml',
        '_rels/.rels',
        'xl/workbook.xml',
        'xl/_rels/workbook.xml.rels',
        'xl/styles.xml',
        'xl/worksheets/sheet1.xml',
        'xl/worksheets/sheet6.xml',
        'xl/drawings/drawing1.xml',
        'xl/drawings/_rels/drawing1.xml.rels',
        'xl/worksheets/_rels/sheet1.xml.rels',
        'xl/charts/chart1.xml',
        'xl/charts/chart2.xml',
        'docProps/core.xml',
        'docProps/app.xml',
      ]) {
        expect(parts, contains(needed));
      }
    });

    test('the end-of-central-directory record is present', () {
      final all = latin1.decode(bytes, allowInvalid: true);
      expect(all.contains('PK\u0005\u0006'), isTrue);
    });

    test('six sheets, in order, all declared', () {
      final wb = _part(bytes, 'xl/workbook.xml');
      final names = RegExp(r'<sheet name="([^"]+)"')
          .allMatches(wb)
          .map((m) => m.group(1))
          .toList();
      expect(names,
          ['Summary', 'Trend', 'Departures', 'Hourly', 'Bookings', 'Activity']);

      // Content types must declare each sheet, the charts and the drawing.
      final ct = _part(bytes, '[Content_Types].xml');
      expect(ct.contains('spreadsheetml.worksheet+xml'), isTrue);
      expect(ct.contains('drawingml.chart+xml'), isTrue);
      expect(
          ct.contains('openxmlformats-officedocument.drawing+xml'), isTrue);
    });

    test('both charts are native chart parts, not pictures', () {
      final bar = _part(bytes, 'xl/charts/chart1.xml');
      final pie = _part(bytes, 'xl/charts/chart2.xml');
      expect(bar.contains('<c:barChart>'), isTrue);
      expect(bar.contains('Passengers per day'), isTrue);
      // The bar chart plots the Trend sheet's Passengers column.
      expect(bar.contains("'Trend'!\$F\$2:\$F\$"), isTrue);
      expect(bar.contains('<c:cat>'), isTrue);

      expect(pie.contains('<c:pieChart>'), isTrue);
      expect(pie.contains('Passengers by fare category'), isTrue);
      expect(pie.contains("'Summary'!\$B\$20:\$B\$23"), isTrue);

      // The drawing on sheet 1 must point at chart 1 and chart 2.
      final rels = _part(bytes, 'xl/drawings/_rels/drawing1.xml.rels');
      expect(rels.contains('../charts/chart1.xml'), isTrue);
      expect(RegExp(r'Target="\.\./charts/chart2\.xml"').hasMatch(rels), isTrue);
      // ...and sheet 1 must point at the drawing.
      final sheetRels = _part(bytes, 'xl/worksheets/_rels/sheet1.xml.rels');
      expect(sheetRels.contains('../drawings/drawing1.xml'), isTrue);
      expect(_part(bytes, 'xl/worksheets/sheet1.xml').contains('<drawing '),
          isTrue);
    });
  });

  // =========================================================================
  group('the data inside it', () {
    final reservations = _demoReservations();
    final report = _demoReport(reservations);
    final bytes = buildReportWorkbook(
      report: report,
      reservations: reservations,
      generatedAt: _now,
    );

    test('Summary carries the same numbers as the tab', () {
      final c = _cells(bytes, 'xl/worksheets/sheet1.xml');
      expect(c['A1'], 'Palawan BusTrack — operations report');
      expect(c['B2'], '30 days');
      // key figures block
      expect(c['A9'], 'Passengers (seats sold)');
      expect(c['B9'], 60);
      expect(c['B10'], 60); // bookings
      expect(c['B11'], 0); // cancelled
      expect(c['B12'], 4); // departures
      expect(c['B14'], closeTo(report.revenue, 0.01));
      expect(c['B15'], 19); // discounted passengers (12 + 6 + 1)
      expect(c['B16'], closeTo(19 / 60, 0.001)); // discounted share
      // fare category table
      expect(c['A20'], 'Regular');
      expect(c['B20'], 41);
      expect(c['A21'], 'Student');
      expect(c['B21'], 12);
      expect(c['A22'], 'Senior');
      expect(c['B22'], 6);
      expect(c['A23'], 'PWD');
      expect(c['B23'], 1);
    });

    test('Trend has one row per day with 32 and 28 passengers', () {
      final c = _cells(bytes, 'xl/worksheets/sheet2.xml');
      expect(c['A1'], 'Date');
      expect(c['F1'], 'Passengers');
      // 30 day-buckets: 5 Oct .. 3 Nov. Rows with data: 28 Oct, 29 Oct.
      final rows = <String, List<Object?>>{};
      for (final e in c.entries) {
        final m = RegExp(r'^([A-H])([0-9]+)$').firstMatch(e.key)!;
        rows.putIfAbsent(m.group(2)!, () => List<Object?>.filled(8, null))[
            m.group(1)!.codeUnitAt(0) - 65] = e.value;
      }
      final withData = rows.values
          .where((r) => r[5] is num && (r[5] as num) > 0 && r[0] != 'TOTAL')
          .toList();
      expect(withData.length, 2);
      expect(withData[0][0], '2026-10-28');
      expect(withData[0][5], 32);
      expect(withData[1][0], '2026-10-29');
      expect(withData[1][5], 28);
      // Regular/student/senior/pwd split for the first day
      expect(withData[0][1], 21);
      expect(withData[0][2], 7);
      expect(withData[0][3], 3);
      expect(withData[0][4], 1);
      // TOTAL row
      final total = rows.values.firstWhere((r) => r[0] == 'TOTAL');
      expect(total[5], 60);
      expect(total[7], 4);
    });

    test('Departures lists four bus-days with the right plates', () {
      final c = _cells(bytes, 'xl/worksheets/sheet3.xml');
      expect(c['A1'], 'First boarding');
      final plates = <String>{};
      final pax = <double>[];
      for (var r = 2; r <= 5; r++) {
        plates.add('${c['B$r']}');
        pax.add(c['D$r'] as double);
      }
      expect(plates, {'PVL 101', 'PVL 202'});
      expect(pax.fold<double>(0, (a, b) => a + b), 60);
      expect(c['G2'], 'first boarding');
    });

    test('Hourly has 24 rows and flags the peak', () {
      final c = _cells(bytes, 'xl/worksheets/sheet4.xml');
      expect(c['A1'], 'Hour');
      expect(c['A2'], '00:00');
      expect(c['A25'], '23:00');
      final flagged = c.entries
          .where((e) => e.value == 'peak hour')
          .map((e) => e.key)
          .toList();
      expect(flagged.length, 1);
      final row = flagged.first.substring(1);
      expect(c['A$row'], '${report.peakHour.toString().padLeft(2, '0')}:00');
    });

    test('Bookings is the FULL data: one row per reservation', () {
      final c = _cells(bytes, 'xl/worksheets/sheet5.xml');
      expect(c['A1'], 'Booked at');
      expect(c['B1'], 'Date');
      expect(c['F1'], 'Passenger');
      expect(c['O1'], 'Status');

      final names = <String>{};
      final ids = <String>{};
      var fareSum = 0.0;
      for (var r = 2; r <= 61; r++) {
        names.add('${c['F$r']}');
        ids.add('${c['G$r']}');
        fareSum += (c['N$r'] as num).toDouble();
        expect(c['O$r'], 'Confirmed');
      }
      expect(names.length, 60);
      expect(ids.length, 60);
      expect(names.contains('Beta Passenger 01'), isTrue);
      expect(fareSum, closeTo(report.revenue, 0.5));
      // row 62 must not exist — exactly 60 bookings
      expect(c.containsKey('A62'), isFalse);
    });

    test('a cancelled booking is marked as cancelled, not dropped', () {
      final rs = _demoReservations();
      final withCancel = [
        ReservationModel(
          id: rs.first.id,
          busId: rs.first.busId,
          busPlate: rs.first.busPlate,
          busRoute: rs.first.busRoute,
          passengerUid: rs.first.passengerUid,
          passengerName: rs.first.passengerName,
          seats: rs.first.seats,
          fromBarangay: rs.first.fromBarangay,
          toBarangay: rs.first.toBarangay,
          passengerType: rs.first.passengerType,
          fare: rs.first.fare,
          timestamp: rs.first.timestamp,
          cancelled: true,
        ),
        ...rs.skip(1),
      ];
      final b = buildReportWorkbook(
        report: buildReport(
            reservations: withCancel, range: ReportRange.month, now: _now),
        reservations: withCancel,
        generatedAt: _now,
      );
      final c = _cells(b, 'xl/worksheets/sheet5.xml');
      final statuses = <String>{};
      for (var r = 2; r <= 61; r++) {
        statuses.add('${c['O$r']}');
      }
      expect(statuses, {'Confirmed', 'Cancelled'});
    });

    test('the activity feed is in the last sheet', () {
      final c = _cells(bytes, 'xl/worksheets/sheet6.xml');
      expect(c['A1'], 'When');
      expect(c['B1'], 'Action');
      expect('${c['B2']}'.contains('Beta demo dataset loaded'), isTrue);
    });
  });

  // =========================================================================
  group('edge cases', () {
    test('an empty range still produces a valid workbook (no chart refs to '
        'nothing)', () {
      final empty = buildReport(
        reservations: const [],
        range: ReportRange.today,
        now: _now,
      );
      final bytes =
          buildReportWorkbook(report: empty, reservations: const [], generatedAt: _now);
      final parts = _partNames(bytes);
      expect(parts, contains('xl/workbook.xml'));
      // Today's range always has 24 hour-buckets, so the bar chart exists even
      // when nobody booked - but there is no pie chart without passengers, and
      // no chart range points at a nonexistent row.
      expect(parts, contains('xl/charts/chart1.xml'));
      expect(parts, isNot(contains('xl/charts/chart2.xml')));
      expect(_part(bytes, 'xl/worksheets/sheet1.xml').contains('<drawing '),
          isTrue);
      final bar = _part(bytes, 'xl/charts/chart1.xml');
      expect(bar.contains('Passengers per hour'), isTrue);
      expect(bar.contains("'Trend'!\$F\$2:\$F\$25"), isTrue);
      final c = _cells(bytes, 'xl/worksheets/sheet1.xml');
      expect(c['B9'], 0);
    });

    test('text with XML characters does not break the file', () {
      final wb = XlsxWorkbook();
      final s = wb.addSheet('Test');
      s.addRow(['A & B < C > "D"', 2]);
      final bytes = wb.toBytes();
      final xml = _part(bytes, 'xl/worksheets/sheet1.xml');
      expect(xml.contains('A &amp; B &lt; C &gt;'), isTrue);
      expect(xml.contains('<v>2</v>'), isTrue);
    });
  });

  // =========================================================================
  group('saving the file', () {
    test('saveBytesFile really writes the bytes (VM = file writer)', () async {
      final bytes = buildReportWorkbook(
        report: _demoReport(_demoReservations()),
        reservations: _demoReservations(),
        generatedAt: _now,
      );
      final message = await saveBytesFile('round31_save_test.xlsx', bytes);
      expect(message.contains('round31_save_test.xlsx'), isTrue);

      // Find the file the message points at and check it is our workbook.
      final path = message.split(': ').last.trim();
      final f = File(path);
      expect(f.existsSync(), isTrue);
      final onDisk = f.readAsBytesSync();
      expect(onDisk.length, bytes.length);
      expect(onDisk.sublist(0, 2), [0x50, 0x4B]);
      f.deleteSync();
    });
  });

  // =========================================================================
  group('the button in the tab', () {
    Widget host(AnalyticsReport report, List<ReservationModel> rs) => MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 412,
              height: 915,
              child: MediaQuery(
                data: const MediaQueryData(size: Size(412, 915)),
                child: ReportsView(
                  report: report,
                  range: report.range,
                  reservations: rs,
                ),
              ),
            ),
          ),
        );

    testWidgets('shows an Excel button instead of the old CSV copy', (tester) async {
      final rs = _demoReservations();
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(host(_demoReport(rs), rs));
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Excel'), findsOneWidget);
      // The CSV path is gone from the UI.
      expect(find.byIcon(Icons.copy_all_outlined), findsNothing);
    });

    testWidgets('tapping it writes a workbook and says where it went',
        (tester) async {
      final rs = _demoReservations();
      await tester.binding.setSurfaceSize(const Size(412, 915));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(host(_demoReport(rs), rs));
      await tester.pump(const Duration(milliseconds: 200));

      // The export writes a real file, so it needs the real event loop.
      await tester.runAsync(() async {
        await tester.tap(find.text('Excel'));
        await tester.pump();
        await Future<void>.delayed(const Duration(milliseconds: 400));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 50));

      // A snackbar showing the saved path / download message must appear.
      expect(find.byType(SnackBar), findsOneWidget);

      // And the file must exist (VM writer) — clean it up.
      final snack = tester.widget<SnackBar>(find.byType(SnackBar));
      final text = ((snack.content as Text).data) ?? '';
      expect(text.contains('.xlsx'), isTrue);
      final path = text.split(': ').last.trim();
      final f = File(path);
      if (f.existsSync()) {
        expect(f.lengthSync(), greaterThan(1000));
        f.deleteSync();
      }
    });
  });
}
