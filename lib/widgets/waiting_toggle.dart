// lib/widgets/waiting_toggle.dart — NEW FILE (round 8.1)
//
// The "I'm waiting for the bus" switch, extracted so EVERY ticket list can use
// it. It is the only thing that lets the bus personnel see a passenger's
// position, and it owns all of the logic:
//
//   * reads the real GPS fix (no fix -> message, nothing published),
//   * writes ONE document  passenger_locations/{uid}_{busId}  with
//     name / seats / boarding point / coordinates,
//   * refreshes it every 20 s while it is on,
//   * deletes it completely when switched off,
//   * restores the ON state from Firestore after a tab change or restart.
//
// Used by: lib/screens/passenger/my_tickets_tab.dart (the tab passengers see)
// and lib/screens/passenger/tickets_tab.dart.
import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:flutter/material.dart';

import '../models/reservation_model.dart';
import '../models/user_model.dart';
import '../services/location_service.dart';
import '../services/passenger_location_service.dart';
import '../utils/constants.dart';
import 'toast_helper.dart';

class WaitingToggle extends StatefulWidget {
  const WaitingToggle({
    super.key,
    required this.user,
    required this.reservation,
    this.sharingService,
    this.locationService,
    this.compact = false,
  });

  final AppUser user;
  final ReservationModel reservation;

  /// Test / preview injection points. Leave null in the app.
  final PassengerLocationService? sharingService;
  final LocationService? locationService;

  /// Hide the explanatory second line (used in tight cards).
  final bool compact;

  @override
  State<WaitingToggle> createState() => _WaitingToggleState();
}

class _WaitingToggleState extends State<WaitingToggle> {
  static const Color _pink = Color(0xFFE91E63);
  static const Duration _refreshEvery = Duration(seconds: 20);

  late final PassengerLocationService _sharing =
      widget.sharingService ?? PassengerLocationService();

  Timer? _ticker;
  bool _on = false;
  bool _busy = false;
  bool _restored = false;

  String get _busId => widget.reservation.busId;

  @override
  void initState() {
    super.initState();
    _restore();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  /// If a fresh pin for this bus is already in Firestore, the switch must show
  /// ON — otherwise leaving and re-entering the tab would show a lie.
  Future<void> _restore() async {
    if (_restored) return;
    _restored = true;
    try {
      final on = await _sharing.isWaiting(uid: widget.user.uid, busId: _busId);
      if (!mounted) return;
      if (on) {
        setState(() => _on = true);
        _startTicker();
      }
    } catch (_) {
      // Offline or rules denied: the switch simply stays off.
    }
  }

  Future<Position?> _fix() async {
    final loc = widget.locationService ?? LocationService();
    return loc.getCurrentPosition();
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(_refreshEvery, (_) => _refresh());
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  Future<void> _refresh() async {
    final pos = await _fix();
    if (pos == null) return;
    final ok = await _sharing.refresh(
      uid: widget.user.uid,
      busId: _busId,
      lat: pos.latitude,
      lon: pos.longitude,
      accuracy: pos.accuracy,
    );
    if (!ok && mounted) {
      // The pin no longer exists (e.g. it was cleaned up on sign-out).
      _stopTicker();
      setState(() => _on = false);
    }
  }

  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);
    final r = widget.reservation;

    try {
      if (_on) {
        await _sharing.stopWaiting(uid: widget.user.uid, busId: _busId);
        _stopTicker();
        if (mounted) setState(() => _on = false);
        if (mounted) {
          ToastHelper.show(context, 'Stopped sharing your location',
              type: ToastType.warning);
        }
        return;
      }

      final pos = await _fix();
      if (pos == null) {
        if (mounted) {
          ToastHelper.show(
            context,
            'No GPS fix yet — turn on location and try again',
            type: ToastType.error,
          );
        }
        return;
      }

      await _sharing.startWaiting(
        uid: widget.user.uid,
        name: widget.user.displayName.isEmpty
            ? widget.user.username
            : widget.user.displayName,
        busId: _busId,
        lat: pos.latitude,
        lon: pos.longitude,
        accuracy: pos.accuracy,
        seats: r.seats,
        fromBarangay: r.fromBarangay,
        toBarangay: r.toBarangay,
      );
      if (mounted) setState(() => _on = true);
      _startTicker();
      if (mounted) {
        ToastHelper.show(
            context, 'The bus personnel can now see where you are waiting',
            type: ToastType.success);
      }
    } catch (e) {
      if (mounted) {
        ToastHelper.show(context, 'Could not update sharing: $e',
            type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final place = widget.reservation.fromBarangay;
    final where = place.isEmpty ? 'your stop' : place;

    return Material(
      color: _on ? _pink.withValues(alpha: 0.10) : AppColors.surfaceLight,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _busy ? null : _toggle,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: _on ? _pink : AppColors.border,
              width: _on ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                _on ? Icons.person_pin_circle : Icons.person_pin_circle_outlined,
                size: 18,
                color: _on ? _pink : AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _on ? 'Sharing your location' : "I'm waiting for the bus",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: _on ? _pink : AppColors.textPrimary,
                      ),
                    ),
                    if (!widget.compact)
                      Text(
                        _on
                            ? 'The bus personnel can see you at $where. Tap to stop.'
                            : 'Lets the bus personnel see where you wait at $where.',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 10,
                          height: 1.25,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (_busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Switch.adaptive(
                  value: _on,
                  activeThumbColor: _pink,
                  activeTrackColor: _pink.withValues(alpha: 0.35),
                  onChanged: (_) => _toggle(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
