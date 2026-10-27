import 'dart:async';

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

import '../models/bus_model.dart';
import '../services/eta_service.dart';
import '../utils/constants.dart';

/// Arrival card for the passenger tracker.
///
/// Same public API as before — `EtaCard(bus: ..., destination: ...)` — so no
/// call site has to change:
///
/// ```dart
/// EtaCard(bus: bus, destination: _myLocation ?? _palawanCenter)
/// ```
///
/// What actually changed (whole file replacement):
///
///  1. It is now a StatefulWidget with a 1-second ticker. Before, the card was
///     stateless and lived inside a `StreamBuilder` fed by Firestore, so the
///     label was only recomputed when a bus document changed. If a driver's
///     phone lost signal or the trip ended, NOTHING arrived from Firestore,
///     so the card kept showing a frozen "Arriving In ~5 min" forever and
///     never flipped to "Signal lost". Now the card re-evaluates itself every
///     second: the countdown ages, the 30-second staleness gradient appears,
///     and the label degrades to `Signal lost • Last seen 6m ago`.
///  2. The age line is truthful ("no update for 3m") instead of the old
///     hard-coded "· last update >30s" string that was printed for ANY stale
///     bus no matter how old the ping was.
///  3. Every text sits in a Flexible/Expanded with maxLines + ellipsis, so the
///     card cannot overflow on a 320 dp phone (round-2 bug class).
///
/// The ETA number itself still comes from `EtaService.etaLabel`, i.e. the
/// same road-snapped engine that is unit-tested separately — this file only
/// displays it.
class EtaCard extends StatefulWidget {
  final BusModel bus;
  final LatLng destination;

  const EtaCard({super.key, required this.bus, required this.destination});

  @override
  State<EtaCard> createState() => _EtaCardState();
}

class _EtaCardState extends State<EtaCard> {
  /// One tick per second. Cheap (a single card rebuilt in place), and fine
  /// enough granularity to cross the 30-second staleness threshold promptly.
  late final Timer _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker.cancel();
    super.dispose();
  }

  /// Whole seconds since the driver app last reported, or null when the raw
  /// model carries no timestamp at all. A fix "from the future" (clock skew)
  /// is reported as 0, not as a negative age.
  int? get _ageSeconds {
    final t = widget.bus.lastUpdated;
    if (t == null) return null;
    final s = DateTime.now().difference(t).inSeconds;
    return s < 0 ? 0 : s;
  }

  bool get _isEstimated => _ageSeconds == null || _ageSeconds! > 30;

  String _ageText(int seconds) {
    if (seconds < 60) return '${seconds}s';
    final m = seconds ~/ 60;
    if (m < 60) return '${m}m';
    final h = m ~/ 60;
    return '${h}h ${m % 60}m';
  }

  @override
  Widget build(BuildContext context) {
    final bus = widget.bus;
    final destination = widget.destination;

    final label = EtaService.etaLabel(bus, destination);
    final distanceKm =
    EtaService.distanceKm(bus.lat, bus.lon, destination.latitude, destination.longitude);
    final age = _ageSeconds;

    // The engine's own status, when the caller wants it: "Bus already passed
    // you" / "Not on trip" / "No telemetry" arrive through the label already;
    // only the wording above the number changes here.
    final String heading;
    if (age == null) {
      heading = 'No driver data';
    } else if (_isEstimated) {
      heading = 'Estimated Arrival';
    } else {
      heading = 'Arriving In';
    }

    final String subline;
    if (age == null) {
      subline = '${distanceKm.toStringAsFixed(1)} km away · driver never reported';
    } else if (_isEstimated) {
      subline = '${distanceKm.toStringAsFixed(1)} km away · no update for ${_ageText(age)}';
    } else {
      subline = '${distanceKm.toStringAsFixed(1)} km away · updated ${_ageText(age)} ago';
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: _isEstimated
              ? [AppColors.warning, AppColors.warning.withValues(alpha: 0.7)]
              : [AppColors.primary, AppColors.teal],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            _isEstimated ? Icons.access_time : Icons.timer_outlined,
            color: Colors.white,
            size: 32,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  heading,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.3,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subline,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
