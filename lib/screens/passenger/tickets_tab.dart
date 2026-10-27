import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../../models/reservation_model.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/location_service.dart';
import '../../services/passenger_location_service.dart';
import '../../utils/constants.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/toast_helper.dart';
import 'my_ticket_screen.dart';

// lib/screens/passenger/tickets_tab.dart — FULL REPLACEMENT FILE
//
// ROUND-7: "I'm waiting for the bus".
//
// Each active ticket now has a button that shares this phone's position with the
// personnel of THAT bus only. While it is on, the position is refreshed every
// 20 seconds. Press it again (or leave it off) and the shared position is
// deleted — nothing is left in Firestore, and nothing was ever published until
// the passenger asked for it.
//
// FIXES THE "A RenderFlex overflowed by 17 pixels" error on the dashboard.
//
// The action row was:
//
//     Row(children: [
//       Expanded(child: OutlinedButton.icon(label: Text('View Ticket'))),
//       SizedBox(width: 8),
//       OutlinedButton.icon(label: Text('Cancel')),   // <-- NOT flexible
//     ])
//
// The unconstrained "Cancel" button takes all the width it wants, so the
// Expanded "View Ticket" button is squeezed below the width its own internal
// Row (icon + label) needs — and that internal Row is what overflows, which is
// why the message names a *button*.
//
// Both buttons are now Expanded and their labels truncate, so it cannot
// overflow at any screen width.

class TicketsTab extends StatefulWidget {
  final AppUser user;

  /// Optional injection point (tests / previews). Leave null in the app.
  final FirestoreService? service;

  /// Optional injection point for the "I'm waiting" sharing (tests / previews).
  final PassengerLocationService? passengerLocationService;

  /// Optional injection point for the GPS read (tests / previews).
  final LocationService? locationService;

  const TicketsTab({
    super.key,
    required this.user,
    this.service,
    this.passengerLocationService,
    this.locationService,
  });

  @override
  State<TicketsTab> createState() => _TicketsTabState();
}

class _TicketsTabState extends State<TicketsTab> {
  late final FirestoreService _svc = widget.service ?? FirestoreService();
  late final PassengerLocationService _sharing =
      widget.passengerLocationService ?? PassengerLocationService();

  /// Buses this phone is currently sharing a position for.
  final Set<String> _waitingBusIds = <String>{};

  /// Buses whose sharing state has already been read back from Firestore.
  final Set<String> _checked = <String>{};

  /// One refresher for all of them (every 20 s), cancelled with the screen.
  Timer? _ticker;
  bool _busy = false;

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<Position?> _fix() async {
    // An injected service is authoritative (tests): never fall through to the
    // real GPS plugin in that case.
    final loc = widget.locationService ?? LocationService();
    return loc.getCurrentPosition();
  }

  /// Restore the switch after a tab change / app restart: if a fresh ping for
  /// this bus is already in Firestore, the switch must show ON.
  void _restoreSharing(ReservationModel r) {
    if (_checked.contains(r.busId)) return;
    _checked.add(r.busId);
    _sharing.isWaiting(uid: widget.user.uid, busId: r.busId).then((on) {
      if (!mounted || !on) return;
      setState(() => _waitingBusIds.add(r.busId));
      _ensureTicker();
    }).catchError((Object _) {});
  }

  void _ensureTicker() {
    if (_waitingBusIds.isEmpty) {
      _ticker?.cancel();
      _ticker = null;
      return;
    }
    if (_ticker?.isActive ?? false) return;
    _ticker = Timer.periodic(const Duration(seconds: 20), (_) => _refreshAll());
  }

  Future<void> _refreshAll() async {
    if (_waitingBusIds.isEmpty) {
      _ticker?.cancel();
      _ticker = null;
      return;
    }
    final pos = await _fix();
    if (pos == null) return;
    for (final busId in _waitingBusIds.toList()) {
      final ok = await _sharing.refresh(
        uid: widget.user.uid,
        busId: busId,
        lat: pos.latitude,
        lon: pos.longitude,
        accuracy: pos.accuracy,
      );
      // The pin no longer exists (signed out, cleaned up): stop pretending.
      if (!ok && mounted) setState(() => _waitingBusIds.remove(busId));
    }
  }

  Future<void> _toggleWaiting(ReservationModel r) async {
    if (_busy) return;
    setState(() => _busy = true);
    final busId = r.busId;
    final wasOn = _waitingBusIds.contains(busId);

    try {
      if (wasOn) {
        await _sharing.stopWaiting(uid: widget.user.uid, busId: busId);
        if (mounted) setState(() => _waitingBusIds.remove(busId));
        _ensureTicker();
        if (mounted) {
          ToastHelper.show(context, 'Stopped sharing your location',
              type: ToastType.warning);
        }
      } else {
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
          busId: busId,
          lat: pos.latitude,
          lon: pos.longitude,
          accuracy: pos.accuracy,
          seats: r.seats,
          fromBarangay: r.fromBarangay,
          toBarangay: r.toBarangay,
        );
        if (mounted) setState(() => _waitingBusIds.add(busId));
        _ensureTicker();
        if (mounted) {
          ToastHelper.show(
              context, 'The bus personnel can now see where you are waiting',
              type: ToastType.success);
        }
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
    final user = widget.user;
    return StreamBuilder<List<ReservationModel>>(
      stream: _svc.streamReservations(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final mine = (snap.data ?? [])
            .where((r) => r.passengerUid == user.uid && !r.cancelled)
            .toList();

        if (mine.isEmpty) {
          return const EmptyState(
            icon: Icons.confirmation_num_outlined,
            title: 'No tickets yet',
            message:
            'Book a bus from the Dashboard tab to see your tickets here.',
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: mine.length,
          itemBuilder: (context, i) {
            final r = mine[i];
            // Read back the real sharing state once per bus (survives tab
            // switches and app restarts).
            _restoreSharing(r);
            return GestureDetector(
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => MyTicketScreen(reservation: r),
                ),
              ),
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.divider),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withValues(alpha: 0.05),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r.busPlate,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: r.driverAccepted
                                ? AppColors.success.withValues(alpha: 0.15)
                                : AppColors.warning.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            r.driverAccepted ? 'ACCEPTED' : 'PENDING',
                            style: TextStyle(
                              color: r.driverAccepted
                                  ? AppColors.success
                                  : AppColors.warning,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Icon(Icons.chevron_right,
                            size: 20, color: AppColors.textSecondary),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      r.busRoute,
                      style: const TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (r.seatNumbers.isNotEmpty)
                      Text(
                        'Seat${r.seatNumbers.length > 1 ? "s" : ""} #${r.seatNumbers.join(", #")}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    const SizedBox(height: 4),
                    if (r.from.isNotEmpty && r.to.isNotEmpty)
                      Row(
                        children: [
                          const Icon(Icons.arrow_forward,
                              size: 13, color: AppColors.textSecondary),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${r.from} → ${r.to}',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    const SizedBox(height: 4),
                    Text(
                      'Booked: ${DateFormat.yMMMd().add_jm().format(r.timestamp)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    _WaitingToggle(
                      on: _waitingBusIds.contains(r.busId),
                      busy: _busy,
                      from: r.fromBarangay,
                      onChanged: () => _toggleWaiting(r),
                    ),
                    const SizedBox(height: 8),
                    // Both actions are flexible and their labels ellipsize, so
                    // this row can never overflow ("RenderFlex overflowed").
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: _TicketAction(
                            icon: Icons.confirmation_num_outlined,
                            label: 'View Ticket',
                            color: AppColors.primary,
                            onPressed: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) =>
                                    MyTicketScreen(reservation: r),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: _TicketAction(
                            icon: Icons.cancel_outlined,
                            label: 'Cancel',
                            color: AppColors.danger,
                            onPressed: () async {
                              final confirmed = await showConfirmDialog(
                                context,
                                title: 'Cancel booking?',
                                message: r.driverAccepted
                                    ? 'The driver already accepted this booking. Cancelling will add a strike to your account.'
                                    : 'Your seats will be released back to the bus. No strike will be added.',
                                confirmLabel: 'Cancel Booking',
                                confirmColor: AppColors.danger,
                                icon: Icons.cancel_outlined,
                              );
                              if (!confirmed) return;

                              await _svc.cancelReservation(
                                r.id,
                                addStrike: r.driverAccepted,
                              );

                              if (context.mounted) {
                                ToastHelper.show(
                                  context,
                                  r.driverAccepted
                                      ? 'Booking cancelled — strike added'
                                      : 'Booking cancelled',
                                  type: r.driverAccepted
                                      ? ToastType.warning
                                      : ToastType.success,
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// "I'm waiting for the bus" — the ONLY thing that lets the bus personnel see
/// this passenger's position. Off by default, and reversible at any time.
class _WaitingToggle extends StatelessWidget {
  const _WaitingToggle({
    required this.on,
    required this.busy,
    required this.from,
    required this.onChanged,
  });

  final bool on;
  final bool busy;
  final String from;
  final VoidCallback onChanged;

  static const Color _pink = Color(0xFFE91E63);

  @override
  Widget build(BuildContext context) {
    final place = from.isEmpty ? 'your stop' : from;
    return Material(
      color: on ? _pink.withValues(alpha: 0.10) : AppColors.surfaceLight,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: busy ? null : onChanged,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: on ? _pink : AppColors.border,
              width: on ? 1.4 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                on ? Icons.person_pin_circle : Icons.person_pin_circle_outlined,
                size: 18,
                color: on ? _pink : AppColors.textSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      on
                          ? 'Sharing your location'
                          : "I'm waiting for the bus",
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: on ? _pink : AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      on
                          ? 'The bus personnel can see you at $place. Tap to stop.'
                          : 'Lets the bus personnel see where you wait at $place.',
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
              if (busy)
                const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              else
                Switch.adaptive(
                  value: on,
                  activeThumbColor: _pink,
                  activeTrackColor: _pink.withValues(alpha: 0.35),
                  onChanged: (_) => onChanged(),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An outline button whose icon + label are laid out so the label truncates
/// instead of overflowing when the button is given a narrow width.
class _TicketAction extends StatelessWidget {
  const _TicketAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: color,
        side: BorderSide(color: color, width: 1.4),
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              softWrap: false,
            ),
          ),
        ],
      ),
    );
  }
}
