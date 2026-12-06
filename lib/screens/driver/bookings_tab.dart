// lib/screens/driver/bookings_tab.dart  —  ROUND-38 FULL REPLACEMENT FILE
//
// WHAT THE CREW REPORTED
//   "on the app driver side, i cant see the booking request and i cant see the
//    waiting passenger"
//
// WHY IT HAPPENED — three separate causes, all of them silent:
//
//   1. THE BUS WAS MATCHED BY USERNAME ONLY.
//      This tab did `.where((b) => b.driverUsername == user.username)`.
//      My Bus and the Route map use BusModel.isDrivenBy(uid, username), which
//      tries the Firebase uid FIRST. So when the admin assigned the bus by uid,
//      or the stored username had a different case or a trailing space, or the
//      account had no username at all, this one tab decided "No bus assigned"
//      - while the same crew member could start a trip on the same phone.
//      Now: BusModel.isDrivenBy(uid, username), exactly like the other screens.
//
//   2. THE RESERVATION QUERY NEEDED AN INDEX AND COULD SILENTLY DROP ROWS.
//      streamReservationsForBus() asks for
//          where busId == X  AND  cancelled == false  ORDER BY timestamp DESC
//      Two ways that returns nothing useful: Firestore wants a composite index
//      for it (failure), and an ORDER BY on a field a document does not carry
//      makes Firestore SKIP that document (missing rows). Either way the screen
//      showed "No bookings yet" and the crew had no idea why.
//      Now: streamCrewReservations() asks for busId only - no index to build,
//      no row to lose - and filters and sorts on the device.
//
//   3. WAITING PASSENGERS WERE ONLY EVER DRAWN AS PINS ON THE ROUTE MAP.
//      The Bookings tab never subscribed to them, so a passenger who pressed
//      "I'm waiting for the bus" was invisible unless the crew happened to be
//      looking at the Route tab with a GPS fix. And a ping whose read was
//      refused by Firestore rules produced an empty list with no message.
//      Now: this tab lists them, fresh ones first, with a "Picked up" button,
//      and an actual error card when the read is refused.
//
// Nothing else about the tab changed: same cards, same Accept / Decline flow,
// same details page.

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/bus_model.dart';
import '../../models/passenger_ping.dart';
import '../../models/reservation_model.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/passenger_location_service.dart';
import '../../utils/constants.dart';
import 'booking_details_page.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/toast_helper.dart';

class BookingsTab extends StatefulWidget {
  final AppUser user;

  /// Optional injection points (tests / previews). Normal use: leave them null.
  final FirestoreService? service;
  final PassengerLocationService? pingService;

  const BookingsTab({
    super.key,
    required this.user,
    this.service,
    this.pingService,
  });

  @override
  State<BookingsTab> createState() => _BookingsTabState();
}

class _BookingsTabState extends State<BookingsTab> {
  late final FirestoreService _svc = widget.service ?? FirestoreService();
  late final PassengerLocationService _pings =
      widget.pingService ?? PassengerLocationService();

  /// Both streams are created ONCE (see the round-18 note that used to live
  /// here): the bus document changes every ~15 s while a trip is live, and a
  /// new Stream object on every build would put the list back into the loading
  /// state each time.
  late final Stream<List<BusModel>> _busStream = _svc.streamBuses();

  Stream<List<ReservationModel>>? _resStream;
  String? _resBusId;

  Stream<List<PassengerPing>>? _pingStream;
  String? _pingBusId;

  Stream<List<ReservationModel>> _reservationsFor(String busId) {
    if (_resBusId != busId || _resStream == null) {
      _resBusId = busId;
      _resStream = _svc.streamCrewReservations(busId);
    }
    return _resStream!;
  }

  Stream<List<PassengerPing>> _pingsFor(String busId) {
    if (_pingBusId != busId || _pingStream == null) {
      _pingBusId = busId;
      // includeStale: the crew would rather see "last seen 9 min ago" than an
      // empty tab, because a passenger whose phone slept is still standing at
      // that stop. Stale pins are drawn differently, never as a live one.
      _pingStream = _pings.streamPingsForBus(busId, includeStale: true);
    }
    return _pingStream!;
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    final svc = _svc;

    return StreamBuilder<List<BusModel>>(
      stream: _busStream,
      builder: (context, busSnap) {
        if (busSnap.connectionState == ConnectionState.waiting &&
            !busSnap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final all = busSnap.data ?? const <BusModel>[];

        // ROUND-38 FIX 1 — uid first, then username (BusModel.isDrivenBy).
        final mine = all
            .where((b) =>
                b.isDrivenBy(uid: user.uid, username: user.username))
            .toList();

        if (mine.isEmpty) {
          return _NoBusCard(
            username: user.username,
            uid: user.uid,
            busCount: all.length,
            error: busSnap.error?.toString(),
          );
        }

        final bus = mine.first;

        return StreamBuilder<List<PassengerPing>>(
          stream: _pingsFor(bus.id),
          builder: (context, pingSnap) {
            return StreamBuilder<List<ReservationModel>>(
              stream: _reservationsFor(bus.id),
              builder: (context, resSnap) {
                final bookings = (resSnap.data ?? const <ReservationModel>[])
                    .where((r) => !r.cancelled)
                    .toList();
                final pings = pingSnap.data ?? const <PassengerPing>[];
                final fresh = pings.where((p) => !p.isStale).toList();
                final stale = pings.where((p) => p.isStale).toList();

                final resError = resSnap.error?.toString();
                final pingError = pingSnap.error?.toString();

                final firstLoad = resSnap.connectionState ==
                        ConnectionState.waiting &&
                    resSnap.data == null;

                return RefreshIndicator(
                  onRefresh: () async {
                    // The streams are live; this only gives the crew something
                    // to do when they think the screen is stuck.
                    setState(() {
                      _resStream = null;
                      _resBusId = null;
                      _pingStream = null;
                      _pingBusId = null;
                    });
                  },
                  child: ListView(
                    // Always scrollable so pull-to-refresh works even when the
                    // two lists are short.
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                    children: [
                      _BusHeader(
                        bus: bus,
                        bookings: bookings.length,
                        waiting: fresh.length,
                        stale: stale.length,
                      ),
                      if (pingError != null) ...[
                        const SizedBox(height: 10),
                        _ProblemCard(
                          title: 'Waiting passengers could not be read',
                          detail: pingError,
                          hint: 'This is a Firestore permission rule on the '
                              'passenger locations collection, not a bug in the '
                              'screen. See the fix notes for the driver read '
                              'rule.',
                        ),
                      ],
                      if (resError != null) ...[
                        const SizedBox(height: 10),
                        _ProblemCard(
                          title: 'Booking requests could not be read',
                          detail: resError,
                          hint: 'Usually a Firestore index or permission rule '
                              'on the reservations collection.',
                        ),
                      ],

                      // ---------------- waiting passengers ----------------
                      if (pings.isNotEmpty) ...[
                        const SizedBox(height: 18),
                        _SectionTitle(
                          icon: Icons.person_pin_circle_outlined,
                          text: 'Waiting at the stop',
                          count: fresh.length,
                          color: AppColors.primary,
                        ),
                        const SizedBox(height: 8),
                        for (final p in fresh)
                          _WaitingCard(
                            ping: p,
                            bus: bus,
                            onPickedUp: () => _markPickedUp(p, bus),
                          ),
                        for (final p in stale)
                          _WaitingCard(
                            ping: p,
                            bus: bus,
                            stale: true,
                            onPickedUp: () => _markPickedUp(p, bus),
                          ),
                      ],

                      // ---------------- booking requests ----------------
                      const SizedBox(height: 18),
                      _SectionTitle(
                        icon: Icons.receipt_long_outlined,
                        text: 'Booking requests',
                        count: bookings.length,
                        color: AppColors.success,
                      ),
                      const SizedBox(height: 8),

                      if (firstLoad)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (bookings.isEmpty)
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Text(
                            resError == null
                                ? 'No reservation yet for ${bus.plate}. A '
                                    'booking made in the passenger app appears '
                                    'here the moment it is saved.'
                                : 'The list could not be loaded. See the '
                                    'message above.',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        )
                      else
                        for (final r in bookings)
                          _BookingCard(
                            reservation: r,
                            onTap: () => _openBookingDetails(context, svc, bus, r),
                            onAccept: () => _accept(svc, r),
                            onDecline: () => _decline(context, svc, bus, r),
                          ),

                      if (bookings.isEmpty && pings.isEmpty && !firstLoad)
                        const SizedBox(height: 8),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  // ------------------------------------------------------------------ actions
  Future<void> _markPickedUp(PassengerPing p, BusModel bus) async {
    await _pings.markPickedUp(uid: p.uid, busId: bus.id);
    if (!mounted) return;
    ToastHelper.show(
      context,
      '${p.name} marked as picked up',
      type: ToastType.success,
    );
  }

  Future<void> _accept(FirestoreService svc, ReservationModel r) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Accept this booking?',
      message: 'Confirm ${r.passengerName}\'s reservation '
          '(${_seatLabel(r)})?',
      confirmLabel: 'Accept',
      confirmColor: AppColors.success,
      icon: Icons.check_circle,
    );
    if (!confirmed) return;

    await svc.acceptReservation(r.id);
    if (!mounted) return;
    ToastHelper.show(context, 'Booking accepted!', type: ToastType.success);
  }

  Future<void> _decline(
    BuildContext context,
    FirestoreService svc,
    BusModel bus,
    ReservationModel r,
  ) async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Decline this booking?',
      message: 'Decline ${r.passengerName}\'s reservation? The seats '
          '(${_seatLabel(r)}) will be released back to the bus and the '
          'passenger will need to rebook.',
      confirmLabel: 'Decline',
      confirmColor: AppColors.danger,
      icon: Icons.cancel_outlined,
    );
    if (!confirmed) return;

    await svc.declineBookingWithSeatRelease(
      reservationId: r.id,
      busId: r.busId,
      seatNumbers: r.seatNumbers,
      busCapacity: bus.capacity,
    );
    if (!mounted) return;
    ToastHelper.show(
      context,
      'Booking declined — seats freed',
      type: ToastType.warning,
    );
  }

  void _openBookingDetails(
    BuildContext context,
    FirestoreService svc,
    BusModel bus,
    ReservationModel r,
  ) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BookingDetailsPage(
          bus: bus,
          reservation: r,
          service: svc,
          trackStream: svc.streamCrewReservations(bus.id),
        ),
      ),
    );
  }

  static String _seatLabel(ReservationModel r) => r.seatNumbers.isNotEmpty
      ? 'Seat${r.seatNumbers.length > 1 ? "s" : ""} #${r.seatNumbers.join(", #")}'
      : '${r.seats} seat(s)';
}

// ===========================================================================
// small presentational pieces
// ===========================================================================

String _ageLabel(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inSeconds < 45) return 'just now';
  if (d.inMinutes < 1) return '${d.inSeconds}s ago';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  return '${d.inDays} d ago';
}

class _BusHeader extends StatelessWidget {
  const _BusHeader({
    required this.bus,
    required this.bookings,
    required this.waiting,
    required this.stale,
  });

  final BusModel bus;
  final int bookings;
  final int waiting;
  final int stale;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.directions_bus, color: AppColors.primary, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bus.plate,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  '${bookings} booking${bookings == 1 ? "" : "s"} · '
                  '$waiting waiting${stale > 0 ? " (+$stale older)" : ""}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '${bus.available}/${bus.capacity}',
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppColors.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({
    required this.icon,
    required this.text,
    required this.count,
    required this.color,
  });

  final IconData icon;
  final String text;
  final int count;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Text(
          text,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
        const SizedBox(width: 6),
        if (count > 0)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
      ],
    );
  }
}

class _ProblemCard extends StatelessWidget {
  const _ProblemCard({
    required this.title,
    required this.detail,
    required this.hint,
  });

  final String title;
  final String detail;
  final String hint;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.warning.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.warning.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.warning_amber_rounded,
                  size: 16, color: AppColors.warning),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            detail,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 10.5,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            hint,
            style: const TextStyle(
              fontSize: 10.5,
              fontStyle: FontStyle.italic,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// A passenger who pressed "I'm waiting for the bus".
class _WaitingCard extends StatelessWidget {
  const _WaitingCard({
    required this.ping,
    required this.bus,
    required this.onPickedUp,
    this.stale = false,
  });

  final PassengerPing ping;
  final BusModel bus;
  final VoidCallback onPickedUp;
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final distance = bus.hasLocation
        ? ping.distanceLabelFrom(bus.lat, bus.lon)
        : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: stale
              ? AppColors.border
              : AppColors.primary.withValues(alpha: 0.45),
          width: stale ? 1 : 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                stale ? Icons.person_off_outlined : Icons.person_pin_circle,
                size: 18,
                color: stale ? AppColors.textSecondary : AppColors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  ping.name.isEmpty ? 'Passenger' : ping.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (stale ? AppColors.textSecondary : AppColors.primary)
                      .withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  stale ? 'NOT REFRESHING' : 'WAITING',
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.w800,
                    color:
                        stale ? AppColors.textSecondary : AppColors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            [
              '${ping.seats} seat${ping.seats == 1 ? "" : "s"}',
              if (ping.fromBarangay.isNotEmpty) 'at ${ping.fromBarangay}',
              if (distance != null) distance,
              _ageLabel(ping.updatedAt),
            ].join(' · '),
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onPickedUp,
              icon: const Icon(Icons.directions_bus_filled_outlined, size: 16),
              label: const Text('Picked up'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BookingCard extends StatelessWidget {
  const _BookingCard({
    required this.reservation,
    required this.onTap,
    required this.onAccept,
    required this.onDecline,
  });

  final ReservationModel reservation;
  final VoidCallback onTap;
  final VoidCallback onAccept;
  final VoidCallback onDecline;

  @override
  Widget build(BuildContext context) {
    final r = reservation;
    final seatLabel = r.seatNumbers.isNotEmpty
        ? 'Seat${r.seatNumbers.length > 1 ? "s" : ""} #${r.seatNumbers.join(", #")}'
        : '${r.seats} seat(s)';

    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.border),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.06),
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
                    r.passengerName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: r.driverAccepted
                        ? AppColors.success.withValues(alpha: 0.15)
                        : AppColors.warning.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    r.driverAccepted ? 'ACCEPTED' : 'PENDING',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: r.driverAccepted
                          ? AppColors.success
                          : AppColors.warning,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              '$seatLabel · ₱${r.fare.toStringAsFixed(2)}',
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.arrow_forward,
                    size: 13, color: AppColors.textSecondary),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    '${r.fromBarangay} → ${r.toBarangay}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                const Icon(Icons.access_time,
                    size: 13, color: AppColors.textSecondary),
                const SizedBox(width: 4),
                Text(
                  'Booked: ${DateFormat.yMMMd().add_jm().format(r.timestamp)}',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            if (!r.driverAccepted) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: onDecline,
                      icon: const Icon(Icons.cancel_outlined, size: 16),
                      label: const Text('Decline'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: const BorderSide(
                            color: AppColors.danger, width: 1.4),
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: onAccept,
                      icon: const Icon(Icons.check, size: 16),
                      label: const Text('Accept'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Shown when no bus matches this account — and it now says WHY, instead of
/// only "No bus assigned", so the crew can tell the administrator what to fix.
class _NoBusCard extends StatelessWidget {
  const _NoBusCard({
    required this.username,
    required this.uid,
    required this.busCount,
    this.error,
  });

  final String username;
  final String uid;
  final int busCount;
  final String? error;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.directions_bus_outlined,
                size: 42, color: AppColors.textSecondary),
            const SizedBox(height: 12),
            const Text(
              'No bus assigned to this account',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'The administrator must set this account as the driver of a bus '
              '(Buses → Assign driver).\n\n'
              'Account: ${username.isEmpty ? "(no username)" : username}\n'
              'Uid: ${uid.isEmpty ? "(none)" : uid}\n'
              'Buses in the system: $busCount',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                height: 1.45,
                color: AppColors.textSecondary,
              ),
            ),
            if (error != null) ...[
              const SizedBox(height: 10),
              Text(
                error!,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 10.5,
                  color: AppColors.warning,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
