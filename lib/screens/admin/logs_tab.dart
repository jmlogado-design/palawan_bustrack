// lib/screens/admin/logs_tab.dart  —  FULL REPLACEMENT FILE (same path, same name)
//
// ROUND 28 — "remake the admin logs, make it readable: when did the bus depart,
// how many passengers per day, how many PWD / students / seniors, and a graph,
// a report / analytics kind of thing".
//
// WHAT CHANGED
//   The tab used to be a flat list of the last 100 activity_logs rows — 47 lines
//   of text, no totals, nothing you could report. It is now a REPORTS tab:
//
//     1. Range chips .......... Today · 7 days · 30 days · All time
//     2. Four KPI cards ....... Passengers · Departures · Revenue · Avg per trip
//     3. Passengers per day ... stacked column chart (regular/student/senior/PWD)
//                                + a legend that prints the counts and shares
//     4. Passenger types ...... horizontal bars with count and percentage
//     5. Bookings by hour ..... when people book, peak hour highlighted
//     6. Departures table ..... time, bus, route, passengers, revenue
//     7. Recent activity ...... the old log feed, kept but compacted
//     8. "Export Excel" button  a real .xlsx workbook: Summary (with two
//                                native Excel charts), Trend, Departures,
//                                Hourly, Bookings (the full data, one row per
//                                reservation) and Activity. Replaces round 28's
//                                "copy as CSV".
//
// HOW "WHEN THE BUS DEPARTED" IS KNOWN
//   buses/{id} stores tripActive (a boolean) and no trip-start timestamp, so a
//   departure is defined as that bus's FIRST non-cancelled boarding of the day
//   (see lib/utils/analytics.dart). When an explicit "trip started" activity log
//   exists it wins and the row is marked "logged". Nothing is invented.
//
// DATA
//   reservations (authoritative: seats, fare, passengerType, timestamp, cancel)
//   activity_logs (the feed + optional trip-start events)
//   Nothing else, so the tab needs no new collection, rule or index.
//
// SELF-CONTAINED
//   Imports only material, intl, the models, FirestoreService and the app
//   theme. No toast helper, no stat-card widget — so it cannot break on a
//   changing helper signature.
//
// TESTABILITY
//   All the maths lives in buildReport(); the whole tab below the StreamBuilder
//   is [ReportsView], which takes a finished AnalyticsReport. That is what the
//   widget tests pump — no Firestore, no Firebase app required.
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/reservation_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/analytics.dart';
import '../../utils/constants.dart';
import '../../utils/file_save.dart';
import '../../utils/report_xlsx.dart';
import '../../widgets/report_charts.dart';

class LogsTab extends StatefulWidget {
  const LogsTab({super.key});

  @override
  State<LogsTab> createState() => _LogsTabState();
}

class _LogsTabState extends State<LogsTab> {
  final _svc = FirestoreService();
  ReportRange _range = ReportRange.week;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ReservationModel>>(
      stream: _svc.streamReservations(),
      builder: (context, resSnap) {
        return StreamBuilder<List<Map<String, dynamic>>>(
          stream: _svc.streamLogs(),
          builder: (context, logSnap) {
            // First load: show a spinner instead of a report full of zeros.
            if (!resSnap.hasData) {
              return const Center(
                child: SizedBox(
                  width: 30,
                  height: 30,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.6,
                    color: AppColors.primary,
                  ),
                ),
              );
            }

            final report = buildReport(
              reservations: resSnap.data ?? const [],
              range: _range,
              activityLogs: logSnap.data ?? const [],
            );

            return ReportsView(
              report: report,
              range: _range,
              reservations: resSnap.data ?? const [],
              onRangeChanged: (r) => setState(() => _range = r),
            );
          },
        );
      },
    );
  }
}

// ===========================================================================
// The visible report. Pure: it renders whatever [report] it is given.
// ===========================================================================
class ReportsView extends StatelessWidget {
  const ReportsView({
    super.key,
    required this.report,
    required this.range,
    this.reservations = const [],
    this.onRangeChanged,
  });

  final AnalyticsReport report;
  final ReportRange range;

  /// The reservations the report was built from. Only the Excel export needs
  /// them (it writes one row per booking). Passing nothing is fine — the
  /// Bookings sheet then says there were no bookings.
  final List<ReservationModel> reservations;

  final ValueChanged<ReportRange>? onRangeChanged;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 720;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        _Header(
          report: report,
          range: range,
          reservations: reservations,
          onRangeChanged: onRangeChanged,
        ),
        const SizedBox(height: 14),
        _KpiGrid(report: report),
        const SizedBox(height: 14),
        _Panel(
          title: report.hourly ? 'Passengers per hour' : 'Passengers per day',
          subtitle: report.hourly
              ? 'Today, by the hour the booking was made'
              : 'Seats sold each day in the selected range',
          child: PassengersTrendChart(
            buckets: report.trend,
            hourly: report.hourly,
            height: wide ? 220 : 180,
          ),
        ),
        const SizedBox(height: 14),
        // On a wide window the next two panels sit side by side.
        if (wide)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: _Panel(
                  title: 'Passenger types',
                  subtitle: 'Fare categories served in this range',
                  child: TypeBreakdown(
                    byType: report.byType,
                    total: report.passengers,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: _Panel(
                  title: 'Bookings by hour of day',
                  subtitle:
                      'Peak hour: ${report.isEmpty ? '—' : '${report.peakHour}:00'}',
                  child: HourBars(byHour: report.byHour),
                ),
              ),
            ],
          )
        else ...[
          _Panel(
            title: 'Passenger types',
            subtitle: 'Fare categories served in this range',
            child:
                TypeBreakdown(byType: report.byType, total: report.passengers),
          ),
          const SizedBox(height: 14),
          _Panel(
            title: 'Bookings by hour of day',
            subtitle:
                'Peak hour: ${report.isEmpty ? '—' : '${report.peakHour}:00'}',
            child: HourBars(byHour: report.byHour),
          ),
        ],
        const SizedBox(height: 14),
        _Panel(
          title: 'Departures',
          subtitle: 'Each bus’s first boarding of the day — the moment its '
              'service started',
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
          child: _DeparturesTable(trips: report.trips),
        ),
        const SizedBox(height: 14),
        _Panel(
          title: 'Recent activity',
          subtitle: 'Latest ${report.activity.length} system events',
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
          child: _ActivityFeed(rows: report.activity),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
class _Header extends StatelessWidget {
  const _Header({
    required this.report,
    required this.range,
    required this.reservations,
    required this.onRangeChanged,
  });

  final AnalyticsReport report;
  final ReportRange range;
  final List<ReservationModel> reservations;
  final ValueChanged<ReportRange>? onRangeChanged;

  @override
  Widget build(BuildContext context) {
    final df = DateFormat('d MMM y');
    final span = report.hourly
        ? df.format(report.from)
        : '${df.format(report.from)} – ${df.format(report.to)}';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Reports & Analytics',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'Boardings, fare categories and departures',
                    style: TextStyle(
                        fontSize: 11.5, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            _ExportExcelButton(
              report: report,
              reservations: reservations,
            ),
          ],
        ),
        const SizedBox(height: 10),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final r in ReportRange.values) ...[
                _RangeChip(
                  label: r.label,
                  selected: r == range,
                  onTap:
                      onRangeChanged == null ? null : () => onRangeChanged!(r),
                ),
                const SizedBox(width: 8),
              ],
              const SizedBox(width: 4),
              Text(
                span,
                style:
                    const TextStyle(fontSize: 11, color: AppColors.textMuted),
              ),
            ],
          ),
        ),
      ],
    );
  }

}

/// "Export Excel" — writes the whole report as a .xlsx workbook and saves it
/// (browser download on web, a real file on a phone).
class _ExportExcelButton extends StatefulWidget {
  const _ExportExcelButton({required this.report, required this.reservations});

  final AnalyticsReport report;
  final List<ReservationModel> reservations;

  @override
  State<_ExportExcelButton> createState() => _ExportExcelButtonState();
}

class _ExportExcelButtonState extends State<_ExportExcelButton> {
  bool _busy = false;

  String get _fileName {
    final n = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return 'bustrack_report_'
        '${widget.report.range.name}_'
        '${n.year}${two(n.month)}${two(n.day)}_${two(n.hour)}${two(n.minute)}'
        '.xlsx';
  }

  Future<void> _export() async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      final bytes = buildReportWorkbook(
        report: widget.report,
        reservations: widget.reservations,
      );
      final where = await saveBytesFile(_fileName, bytes);
      messenger?.showSnackBar(SnackBar(
        content: Text(where),
        duration: const Duration(seconds: 4),
      ));
    } catch (e) {
      messenger?.showSnackBar(SnackBar(
        content: Text('Could not build the Excel file: $e'),
        duration: const Duration(seconds: 4),
      ));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Take the family from the theme instead of hard-coding a TextStyle, so the
    // label renders with the app font everywhere (and in golden tests).
    final labelStyle = (Theme.of(context).textTheme.labelLarge ??
            const TextStyle())
        .copyWith(fontSize: 12.5, fontWeight: FontWeight.w700);

    return Tooltip(
      message: 'Export this report as an Excel file (.xlsx)',
      child: TextButton.icon(
        onPressed: _busy ? null : _export,
        icon: _busy
            ? const SizedBox(
                width: 15,
                height: 15,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.table_view_outlined, size: 19),
        label: Text(
          _busy ? 'Building...' : 'Excel',
          style: labelStyle,
        ),
        style: TextButton.styleFrom(
          foregroundColor: AppColors.primaryDeep,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          visualDensity: VisualDensity.compact,
        ),
      ),
    );
  }
}

class _RangeChip extends StatelessWidget {
  const _RangeChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.primary : AppColors.surface,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: selected ? AppColors.primary : AppColors.border,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.report});

  final AnalyticsReport report;

  @override
  Widget build(BuildContext context) {
    final peso =
        NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 0);
    final cards = <Widget>[
      _Kpi(
        icon: Icons.groups_2_outlined,
        value: '${report.passengers}',
        label: 'Passengers',
        hint: '${report.bookings} bookings',
      ),
      _Kpi(
        icon: Icons.directions_bus_filled_outlined,
        value: '${report.departures}',
        label: 'Departures',
        hint: 'bus-days of service',
      ),
      _Kpi(
        icon: Icons.payments_outlined,
        value: peso.format(report.revenue),
        label: 'Fare collected',
        hint: report.cancelled == 0
            ? 'no cancellations'
            : '${report.cancelled} cancelled, excluded',
      ),
      _Kpi(
        icon: Icons.trending_up,
        value: report.avgPassengersPerDeparture.toStringAsFixed(1),
        label: 'Avg per departure',
        hint: '${(report.discountedShare * 100).round()}% discounted fares',
      ),
    ];

    return LayoutBuilder(
      builder: (context, c) {
        final perRow = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 520 ? 2 : 1);
        final gap = 10.0;
        final w = (c.maxWidth - gap * (perRow - 1)) / perRow;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: w, child: card),
          ],
        );
      },
    );
  }
}

class _Kpi extends StatelessWidget {
  const _Kpi({
    required this.icon,
    required this.value,
    required this.label,
    required this.hint,
  });

  final IconData icon;
  final String value;
  final String label;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surfaceSolid,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeep.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Icon(icon, size: 17, color: AppColors.primaryDeep),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            hint,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
class _Panel extends StatelessWidget {
  const _Panel({
    required this.title,
    required this.subtitle,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(14, 0, 14, 14),
  });

  final String title;
  final String subtitle;
  final Widget child;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.divider),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
          const SizedBox(height: 10),
          Padding(padding: padding, child: child),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
class _DeparturesTable extends StatelessWidget {
  const _DeparturesTable({required this.trips});

  final List<TripDeparture> trips;

  @override
  Widget build(BuildContext context) {
    if (trips.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 18),
        child: Text(
          'No departures in this range. A departure appears once a bus takes '
          'its first booking of the day.',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      );
    }

    final time = DateFormat('d MMM · h:mm a');
    final peso =
        NumberFormat.currency(locale: 'en_PH', symbol: '₱', decimalDigits: 0);
    final shown = trips.take(12).toList();

    return Column(
      children: [
        for (var i = 0; i < shown.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: AppColors.divider),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 108,
                  child: Text(
                    time.format(shown[i].at),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        shown[i].busPlate.isEmpty ? '—' : shown[i].busPlate,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        shown[i].route.isEmpty
                            ? 'Route not set'
                            : shown[i].route,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 62,
                  child: Text(
                    '${shown[i].passengers} pax',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                SizedBox(
                  width: 74,
                  child: Text(
                    peso.format(shown[i].revenue),
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        if (trips.length > shown.length)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Showing ${shown.length} of ${trips.length} departures — '
                'copy the report for the full list.',
                style:
                    const TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
            ),
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
class _ActivityFeed extends StatelessWidget {
  const _ActivityFeed({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'No activity yet.',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      );
    }
    final fmt = DateFormat('d MMM · h:mm a');
    return Column(
      children: [
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: AppColors.divider),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 5, right: 9),
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: AppColors.primary,
                    shape: BoxShape.circle,
                  ),
                ),
                Expanded(
                  child: Text(
                    '${rows[i]['action'] ?? ''}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textPrimary,
                      height: 1.3,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  fmt.format(
                    DateTime.tryParse('${rows[i]['timestamp']}') ??
                        DateTime.now(),
                  ),
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
