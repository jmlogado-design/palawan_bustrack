// lib/utils/analytics.dart  —  NEW FILE (round 28)
//
// THE REPORT ENGINE BEHIND THE ADMIN "REPORTS" TAB
// ---------------------------------------------------------------------------
// Pure Dart. No Flutter imports, no Firestore imports, no clocks hidden inside:
// every input is a parameter, so the numbers can be unit-tested exactly.
//
// WHAT IT ANSWERS
//   * how many passengers travelled, per day and in total
//   * how many were regular / student / senior / PWD
//   * how much fare was collected (cancelled bookings excluded)
//   * when each bus STARTED its day's service   <- "when did the bus depart"
//   * which hours of the day passengers book
//   * a CSV of the daily table, for a written report
//
// WHERE THE NUMBERS COME FROM
//   reservations/{id}  — the authoritative record: seats, fare, passengerType,
//                        timestamp, cancelled, driverAccepted, busPlate, route.
//   activity_logs       — only used for the "recent activity" feed and to
//                        upgrade a departure's source when a trip-start event
//                        has been logged.
//
// WHY "DEPARTURE" IS DEFINED THIS WAY
//   The schema has no explicit `tripStartedAt` on buses/{id} — tripActive is a
//   boolean with no timestamp. So a departure is defined as:
//
//       one bus's FIRST non-cancelled boarding on one calendar day
//
//   That is the earliest moment we can prove the bus was serving passengers
//   that day. If activity_logs ever contains an explicit trip-start event
//   ("trip started", "departed ..."), that timestamp is used instead and the
//   row is marked [TripDeparture.fromLog]. The UI says so; it never pretends
//   to know a departure minute it does not have.

import '../models/reservation_model.dart';

/// The four fare categories used across the app.
const List<String> kPassengerTypes = ['regular', 'student', 'senior', 'pwd'];

String passengerTypeLabel(String type) => switch (type) {
      'student' => 'Student',
      'senior' => 'Senior',
      'pwd' => 'PWD',
      _ => 'Regular',
    };

/// Which window the admin is looking at.
enum ReportRange { today, week, month, all }

extension ReportRangeX on ReportRange {
  String get label => switch (this) {
        ReportRange.today => 'Today',
        ReportRange.week => '7 days',
        ReportRange.month => '30 days',
        ReportRange.all => 'All time',
      };

  /// First instant included, or null for "everything".
  DateTime? startFrom(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return switch (this) {
      ReportRange.today => today,
      ReportRange.week => today.subtract(const Duration(days: 6)),
      ReportRange.month => today.subtract(const Duration(days: 29)),
      ReportRange.all => null,
    };
  }
}

/// One column of the trend chart (a day, or an hour when the range is Today).
class TrendBucket {
  const TrendBucket({
    required this.start,
    required this.label,
    required this.byType,
    required this.revenue,
    required this.departures,
    required this.cancelled,
  });

  final DateTime start;
  final String label;
  final Map<String, int> byType;
  final double revenue;
  final int departures;
  final int cancelled;

  int get passengers => byType.values.fold(0, (a, b) => a + b);
}

/// One bus starting one day of service.
class TripDeparture {
  const TripDeparture({
    required this.at,
    required this.busPlate,
    required this.route,
    required this.passengers,
    required this.revenue,
    required this.bookings,
    this.fromLog = false,
  });

  final DateTime at;
  final String busPlate;
  final String route;
  final int passengers;
  final double revenue;
  final int bookings;

  /// True when the time came from an explicit trip-start activity log rather
  /// than from the first boarding of the day.
  final bool fromLog;
}

/// Everything the Reports tab displays, already computed.
class AnalyticsReport {
  const AnalyticsReport({
    required this.range,
    required this.from,
    required this.to,
    required this.hourly,
    required this.passengers,
    required this.bookings,
    required this.cancelled,
    required this.revenue,
    required this.byType,
    required this.trend,
    required this.trips,
    required this.byHour,
    required this.activity,
  });

  final ReportRange range;
  final DateTime from;
  final DateTime to;

  /// True when [trend] holds 24 hour-buckets instead of day-buckets.
  final bool hourly;

  final int passengers; // sum of seats, cancelled excluded
  final int bookings; // number of non-cancelled reservations
  final int cancelled;
  final double revenue;

  /// seats per passenger type, in kPassengerTypes order.
  final Map<String, int> byType;

  final List<TrendBucket> trend;
  final List<TripDeparture> trips;

  /// length 24: seats booked in each hour of the day.
  final List<int> byHour;

  /// recent activity_logs rows (action + timestamp), newest first.
  final List<Map<String, dynamic>> activity;

  int get departures => trips.length;

  bool get isEmpty => passengers == 0 && cancelled == 0;

  double get avgPassengersPerDeparture =>
      departures == 0 ? 0 : passengers / departures;

  int get discounted =>
      (byType['student'] ?? 0) + (byType['senior'] ?? 0) + (byType['pwd'] ?? 0);

  /// 0..1 — share of passengers that used a discounted fare.
  double get discountedShare => passengers == 0 ? 0 : discounted / passengers;

  int get peakHour {
    var best = 0;
    for (var h = 1; h < 24; h++) {
      if (byHour[h] > byHour[best]) best = h;
    }
    return best;
  }
}

/// Build the report. [now] is injected so tests are deterministic.
AnalyticsReport buildReport({
  required List<ReservationModel> reservations,
  required ReportRange range,
  DateTime? now,
  List<Map<String, dynamic>> activityLogs = const [],
}) {
  final at = now ?? DateTime.now();
  final start = range.startFrom(at);
  final today = DateTime(at.year, at.month, at.day);

  bool inRange(DateTime t) => start == null || !t.isBefore(start);

  // ---- split the reservations -------------------------------------------
  final live = <ReservationModel>[];
  var cancelled = 0;
  DateTime? earliest;
  for (final r in reservations) {
    if (earliest == null || r.timestamp.isBefore(earliest)) {
      earliest = r.timestamp;
    }
    if (!inRange(r.timestamp)) continue;
    if (r.cancelled) {
      cancelled++;
    } else {
      live.add(r);
    }
  }

  final firstEver = earliest ?? at;
  final from =
      start ?? DateTime(firstEver.year, firstEver.month, firstEver.day);
  final hourly = range == ReportRange.today;

  // ---- totals ------------------------------------------------------------
  var passengers = 0;
  var revenue = 0.0;
  final byType = {for (final t in kPassengerTypes) t: 0};
  final byHour = List<int>.filled(24, 0);

  for (final r in live) {
    final seats = r.seats <= 0 ? 1 : r.seats;
    passengers += seats;
    revenue += r.fare;
    final type =
        kPassengerTypes.contains(r.passengerType) ? r.passengerType : 'regular';
    byType[type] = (byType[type] ?? 0) + seats;
    byHour[r.timestamp.hour] += seats;
  }

  // ---- trend buckets ----------------------------------------------------
  final trend = <TrendBucket>[];
  if (hourly) {
    for (var h = 0; h < 24; h++) {
      final slot = <String, int>{for (final t in kPassengerTypes) t: 0};
      var rev = 0.0;
      var dep = 0;
      for (final r in live) {
        if (r.timestamp.hour != h) continue;
        final seats = r.seats <= 0 ? 1 : r.seats;
        final type = kPassengerTypes.contains(r.passengerType)
            ? r.passengerType
            : 'regular';
        slot[type] = (slot[type] ?? 0) + seats;
        rev += r.fare;
        dep++;
      }
      trend.add(TrendBucket(
        start: DateTime(at.year, at.month, at.day, h),
        label: '$h',
        byType: slot,
        revenue: rev,
        departures: dep,
        cancelled: 0,
      ));
    }
  } else {
    final days = <DateTime, List<ReservationModel>>{};
    for (final r in live) {
      final key =
          DateTime(r.timestamp.year, r.timestamp.month, r.timestamp.day);
      (days[key] ??= <ReservationModel>[]).add(r);
    }
    final first = DateTime(from.year, from.month, from.day);
    var cursor = first;
    // guard: never build more than ~92 columns even for "All time"
    var guard = 0;
    while (!cursor.isAfter(today) && guard < 92) {
      final rs = days[cursor] ?? const <ReservationModel>[];
      final slot = <String, int>{for (final t in kPassengerTypes) t: 0};
      var rev = 0.0;
      for (final r in rs) {
        final seats = r.seats <= 0 ? 1 : r.seats;
        final type = kPassengerTypes.contains(r.passengerType)
            ? r.passengerType
            : 'regular';
        slot[type] = (slot[type] ?? 0) + seats;
        rev += r.fare;
      }
      trend.add(TrendBucket(
        start: cursor,
        label: '${cursor.day}',
        byType: slot,
        revenue: rev,
        departures: _departuresOn(rs).length,
        cancelled: 0,
      ));
      cursor = cursor.add(const Duration(days: 1));
      guard++;
    }
    // "All time" can be long: keep the most recent 30 columns if it grew.
    if (trend.length > 30) {
      trend.removeRange(0, trend.length - 30);
    }
  }

  // ---- departures (one per bus per day) ---------------------------------
  final trips = _departuresOn(live, logs: activityLogs);
  trips.sort((a, b) => b.at.compareTo(a.at));

  // ---- recent activity feed --------------------------------------------
  final feed = List<Map<String, dynamic>>.from(activityLogs);
  feed.sort((a, b) {
    final ta = DateTime.tryParse('${a['timestamp']}') ?? DateTime(0);
    final tb = DateTime.tryParse('${b['timestamp']}') ?? DateTime(0);
    return tb.compareTo(ta);
  });

  return AnalyticsReport(
    range: range,
    from: from,
    to: at,
    hourly: hourly,
    passengers: passengers,
    bookings: live.length,
    cancelled: cancelled,
    revenue: revenue,
    byType: byType,
    trend: trend,
    trips: trips,
    byHour: byHour,
    activity: feed.take(25).toList(),
  );
}

/// True when an activity_logs action looks like a trip-start event.
bool _isTripStart(String action) {
  final a = action.toLowerCase();
  if (a.contains('cancel') || a.contains('declin')) return false;
  return a.contains('trip started') ||
      a.contains('trip began') ||
      a.contains('trip start') ||
      a.contains('departed') ||
      a.contains('went live') ||
      a.contains('go live');
}

/// Group [rs] by (bus, calendar day) and keep the earliest booking of each.
List<TripDeparture> _departuresOn(
  List<ReservationModel> rs, {
  List<Map<String, dynamic>> logs = const [],
}) {
  final groups = <String, List<ReservationModel>>{};
  for (final r in rs) {
    final day = DateTime(r.timestamp.year, r.timestamp.month, r.timestamp.day);
    final key = '${r.busId}|${day.toIso8601String()}';
    (groups[key] ??= <ReservationModel>[]).add(r);
  }

  final out = <TripDeparture>[];
  groups.forEach((_, group) {
    group.sort((a, b) => a.timestamp.compareTo(b.timestamp));
    final first = group.first;
    var seats = 0;
    var revenue = 0.0;
    for (final r in group) {
      seats += r.seats <= 0 ? 1 : r.seats;
      revenue += r.fare;
    }
    out.add(TripDeparture(
      at: first.timestamp,
      busPlate: first.busPlate.isEmpty ? first.busId : first.busPlate,
      route: first.busRoute,
      passengers: seats,
      revenue: revenue,
      bookings: group.length,
    ));
  });

  // Upgrade from an explicit log when one exists for the same bus + day.
  if (logs.isNotEmpty) {
    for (final log in logs) {
      final action = '${log['action'] ?? ''}';
      if (!_isTripStart(action)) continue;
      final t = DateTime.tryParse('${log['timestamp']}') ?? DateTime(0);
      if (t == DateTime(0)) continue;
      for (var i = 0; i < out.length; i++) {
        final d = out[i];
        final sameDay =
            d.at.year == t.year && d.at.month == t.month && d.at.day == t.day;
        final mentionsPlate =
            d.busPlate.isNotEmpty && action.contains(d.busPlate);
        if (sameDay && mentionsPlate && t.isBefore(d.at)) {
          out[i] = TripDeparture(
            at: t,
            busPlate: d.busPlate,
            route: d.route,
            passengers: d.passengers,
            revenue: d.revenue,
            bookings: d.bookings,
            fromLog: true,
          );
        }
      }
    }
  }

  return out;
}

// ---------------------------------------------------------------------------
// CSV — the "written report" half of the tab
// ---------------------------------------------------------------------------
String reportToCsv(AnalyticsReport r) {
  final b = StringBuffer();
  b.writeln('date,regular,student,senior,pwd,passengers,revenue,departures');
  for (final t in r.trend) {
    b.writeln([
      _csvDate(t.start, r.hourly),
      t.byType['regular'] ?? 0,
      t.byType['student'] ?? 0,
      t.byType['senior'] ?? 0,
      t.byType['pwd'] ?? 0,
      t.passengers,
      t.revenue.toStringAsFixed(2),
      t.departures,
    ].join(','));
  }
  b.writeln('');
  b.writeln('TOTAL,${r.byType['regular'] ?? 0},${r.byType['student'] ?? 0},'
      '${r.byType['senior'] ?? 0},${r.byType['pwd'] ?? 0},'
      '${r.passengers},${r.revenue.toStringAsFixed(2)},${r.departures}');
  b.writeln('');
  b.writeln('departure_time,bus,route,passengers,revenue');
  for (final d in r.trips.reversed) {
    b.writeln([
      '${_csvDate(d.at, false)} ${_two(d.at.hour)}:${_two(d.at.minute)}',
      d.busPlate,
      d.route.replaceAll(',', ' '),
      d.passengers,
      d.revenue.toStringAsFixed(2),
    ].join(','));
  }
  return b.toString();
}

String _two(int v) => v.toString().padLeft(2, '0');

String _csvDate(DateTime d, bool hourly) => hourly
    ? '${d.year}-${_two(d.month)}-${_two(d.day)} ${_two(d.hour)}:00'
    : '${d.year}-${_two(d.month)}-${_two(d.day)}';
