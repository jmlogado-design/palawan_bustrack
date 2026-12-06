// lib/widgets/report_charts.dart  —  NEW FILE (round 28)
//
// CHARTS FOR THE ADMIN REPORTS TAB
// ---------------------------------------------------------------------------
// Hand-painted with CustomPainter on purpose:
//   * no chart package — the project's rule is no new dependencies, and this
//     stays one more thing that cannot break on a Flutter upgrade;
//   * every chart prints its own numbers, so the report is readable even if a
//     colour is hard to tell apart or the screen is a black-and-white printout;
//   * the painters are pure (size + data in, pixels out), so they can be tested
//     by simply pumping them.
//
// COLOURS
//   Three blues from the app palette (deep -> primary -> teal) plus one warm
//   amber for PWD. The amber exists ONLY as a data-encoding colour: with four
//   categories, three blues cannot be told apart reliably at 10 px bar width.
//   It is never used for UI chrome, so the app's colour identity is unchanged.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../utils/analytics.dart';
import '../utils/constants.dart';

/// Chart colour per passenger type, in [kPassengerTypes] order.
const Map<String, Color> kTypeColors = {
  'regular': AppColors.primaryDeep, // #045A85
  'student': AppColors.primary, // #079CE8
  'senior': Color(0xFF2FBCC8), // teal step
  'pwd': Color(0xFFC97A08), // warm accent, data only
};

Color typeColor(String type) => kTypeColors[type] ?? AppColors.primary;

/// Legend chips: colour dot + name + count (and share when a total is given).
class ChartLegend extends StatelessWidget {
  const ChartLegend({
    super.key,
    required this.counts,
    this.total,
    this.compact = false,
  });

  final Map<String, int> counts;
  final int? total;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final int sum = total ?? counts.values.fold<int>(0, (a, b) => a + b);
    return Wrap(
      spacing: compact ? 10 : 16,
      runSpacing: 8,
      children: [
        for (final type in kPassengerTypes)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: typeColor(type),
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                passengerTypeLabel(type),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                '${counts[type] ?? 0}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                ),
              ),
              if (sum > 0) ...[
                const SizedBox(width: 4),
                Text(
                  '${((counts[type] ?? 0) / sum * 100).round()}%',
                  style: const TextStyle(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ],
          ),
      ],
    );
  }
}

/// Stacked columns over time: passengers per day (or per hour).
class PassengersTrendChart extends StatelessWidget {
  const PassengersTrendChart({
    super.key,
    required this.buckets,
    this.height = 190,
    this.hourly = false,
  });

  final List<TrendBucket> buckets;
  final double height;
  final bool hourly;

  @override
  Widget build(BuildContext context) {
    final peak = buckets.fold<int>(
      0,
      (m, b) => math.max(m, b.passengers),
    );
    if (peak == 0) {
      return _ChartEmpty(
        height: height,
        message: 'No passengers in this range yet.',
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: height,
          width: double.infinity,
          child: CustomPaint(
            painter: _StackedBarsPainter(
              buckets: buckets,
              peak: peak,
              hourly: hourly,
              // a CustomPainter has no BuildContext, so the app font is read
              // here and handed in; without it the labels fall back to the
              // platform default and can render as boxes.
              fontFamily: DefaultTextStyle.of(context).style.fontFamily,
            ),
          ),
        ),
        const SizedBox(height: 10),
        ChartLegend(
          counts: {
            for (final t in kPassengerTypes)
              t: buckets.fold<int>(0, (a, b) => a + (b.byType[t] ?? 0)),
          },
          compact: true,
        ),
      ],
    );
  }
}

class _StackedBarsPainter extends CustomPainter {
  _StackedBarsPainter({
    required this.buckets,
    required this.peak,
    required this.hourly,
    this.fontFamily,
  });

  final List<TrendBucket> buckets;
  final int peak;
  final bool hourly;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    const leftGutter = 30.0;
    const bottomGutter = 22.0;
    const topGutter = 14.0;
    final plot = Rect.fromLTRB(
      leftGutter,
      topGutter,
      size.width,
      size.height - bottomGutter,
    );

    // ---- y axis: 4 gridlines with rounded values ------------------------
    final niceMax = _niceCeiling(peak);
    final grid = Paint()
      ..color = AppColors.border.withValues(alpha: 0.55)
      ..strokeWidth = 1;
    for (var i = 0; i <= 4; i++) {
      final v = niceMax / 4 * i;
      final y = plot.bottom - plot.height * (v / niceMax);
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), grid);
      _text(
        canvas,
        v.round().toString(),
        Offset(0, y - 6),
        const TextStyle(fontSize: 9.5, color: AppColors.textMuted),
        maxWidth: leftGutter - 6,
        align: TextAlign.right,
      );
    }

    // ---- bars ------------------------------------------------------------
    final n = buckets.length;
    if (n == 0) return;
    final slot = plot.width / n;
    final barW = math.min(slot * 0.66, 26.0);

    for (var i = 0; i < n; i++) {
      final b = buckets[i];
      final cx = plot.left + slot * i + slot / 2;
      var y = plot.bottom;

      for (final type in kPassengerTypes) {
        final v = b.byType[type] ?? 0;
        if (v == 0) continue;
        final h = plot.height * (v / niceMax);
        final rect = RRect.fromRectAndCorners(
          Rect.fromLTWH(cx - barW / 2, y - h, barW, h),
          topLeft: Radius.circular(h > 6 ? 3 : 0),
          topRight: Radius.circular(h > 6 ? 3 : 0),
        );
        canvas.drawRRect(rect, Paint()..color = typeColor(type));
        y -= h;
      }

      // total on top of the column (only when there is room)
      if (b.passengers > 0 && slot >= 16) {
        _text(
          canvas,
          '${b.passengers}',
          Offset(cx - 14, y - 14),
          const TextStyle(
            fontSize: 9.5,
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w700,
          ),
          maxWidth: 28,
          align: TextAlign.center,
        );
      }

      // x labels — every day for <= 16 columns, else every other
      final showLabel = n <= 16 || i % 2 == 0;
      if (showLabel) {
        _text(
          canvas,
          b.label,
          Offset(cx - 14, plot.bottom + 5),
          const TextStyle(fontSize: 9.5, color: AppColors.textSecondary),
          maxWidth: 28,
          align: TextAlign.center,
        );
      }
    }

    // ---- baseline --------------------------------------------------------
    canvas.drawLine(
      Offset(plot.left, plot.bottom),
      Offset(plot.right, plot.bottom),
      Paint()
        ..color = AppColors.textMuted.withValues(alpha: 0.35)
        ..strokeWidth = 1.2,
    );
  }

  static int _niceCeiling(int peak) {
    if (peak <= 4) return 4;
    final step = peak <= 20 ? 4 : (peak <= 60 ? 10 : (peak <= 200 ? 25 : 100));
    return ((peak / step).ceil()) * step;
  }

  void _text(
    Canvas canvas,
    String s,
    Offset at,
    TextStyle style, {
    required double maxWidth,
    TextAlign align = TextAlign.left,
  }) {
    final tp = TextPainter(
      text: TextSpan(text: s, style: style.copyWith(fontFamily: fontFamily)),
      textDirection: TextDirection.ltr,
      textAlign: align,
    )..layout(maxWidth: maxWidth);
    tp.paint(canvas, at);
  }

  @override
  bool shouldRepaint(covariant _StackedBarsPainter old) =>
      old.peak != peak ||
      old.hourly != hourly ||
      old.fontFamily != fontFamily ||
      old.buckets.length != buckets.length ||
      !identical(old.buckets, buckets);
}

/// Horizontal bars: one row per passenger type, with count and share printed.
class TypeBreakdown extends StatelessWidget {
  const TypeBreakdown({super.key, required this.byType, required this.total});

  final Map<String, int> byType;
  final int total;

  @override
  Widget build(BuildContext context) {
    if (total == 0) {
      return const _ChartEmpty(
        height: 120,
        message: 'No passengers in this range yet.',
      );
    }
    return Column(
      children: [
        for (final type in kPassengerTypes) ...[
          _TypeRow(
            label: passengerTypeLabel(type),
            value: byType[type] ?? 0,
            total: total,
            color: typeColor(type),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _TypeRow extends StatelessWidget {
  const _TypeRow({
    required this.label,
    required this.value,
    required this.total,
    required this.color,
  });

  final String label;
  final int value;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final share = total == 0 ? 0.0 : value / total;
    return Row(
      children: [
        SizedBox(
          width: 62,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: Container(
              height: 14,
              color: AppColors.surfaceSoft,
              child: FractionallySizedBox(
                alignment: Alignment.centerLeft,
                widthFactor: share.clamp(0.0, 1.0),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(6),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        SizedBox(
          width: 78,
          child: Text(
            '$value  ·  ${(share * 100).round()}%',
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Plain bar chart of the 24 hours, used for "when do people book".
class HourBars extends StatelessWidget {
  const HourBars({super.key, required this.byHour, this.height = 120});

  final List<int> byHour;
  final double height;

  @override
  Widget build(BuildContext context) {
    final peak = byHour.fold<int>(0, math.max);
    if (peak == 0) {
      return _ChartEmpty(height: height, message: 'No bookings yet.');
    }
    return SizedBox(
      height: height,
      width: double.infinity, // a bare CustomPaint would size itself to 0
      child: CustomPaint(
        painter: _HourBarsPainter(
          byHour: byHour,
          peak: peak,
          fontFamily: DefaultTextStyle.of(context).style.fontFamily,
        ),
      ),
    );
  }
}

class _HourBarsPainter extends CustomPainter {
  _HourBarsPainter({
    required this.byHour,
    required this.peak,
    this.fontFamily,
  });

  final List<int> byHour;
  final int peak;
  final String? fontFamily;

  @override
  void paint(Canvas canvas, Size size) {
    const bottomGutter = 16.0;
    final plotH = size.height - bottomGutter;
    final slot = size.width / 24;
    final w = math.min(slot * 0.62, 18.0);

    for (var h = 0; h < 24; h++) {
      final v = byHour[h];
      final cx = slot * h + slot / 2;
      final barH = v == 0 ? 0.0 : math.max(3.0, plotH * (v / peak));
      final isPeak = v == peak && v > 0;
      canvas.drawRRect(
        RRect.fromRectAndCorners(
          Rect.fromLTWH(cx - w / 2, plotH - barH, w, barH),
          topLeft: const Radius.circular(3),
          topRight: const Radius.circular(3),
        ),
        Paint()
          ..color = isPeak
              ? AppColors.primaryDeep
              : AppColors.primary.withValues(alpha: v == 0 ? 0.16 : 0.72),
      );
      // label every 3 hours, plus the peak hour
      if (h % 3 == 0 || isPeak) {
        final tp = TextPainter(
          text: TextSpan(
            text: '$h',
            style: TextStyle(
              fontFamily: fontFamily,
              fontSize: 8.5,
              fontWeight: isPeak ? FontWeight.w800 : FontWeight.w400,
              color: isPeak ? AppColors.textPrimary : AppColors.textMuted,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, Offset(cx - tp.width / 2, plotH + 3));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _HourBarsPainter old) =>
      old.peak != peak ||
      old.fontFamily != fontFamily ||
      !identical(old.byHour, byHour);
}

class _ChartEmpty extends StatelessWidget {
  const _ChartEmpty({required this.height, required this.message});

  final double height;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surfaceSoft,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.divider),
      ),
      child: Text(
        message,
        style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
      ),
    );
  }
}
