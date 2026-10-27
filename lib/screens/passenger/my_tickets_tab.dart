import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/reservation_model.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/passenger_location_service.dart';
import '../../utils/constants.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/toast_helper.dart';
import '../../widgets/waiting_toggle.dart';
import 'my_ticket_screen.dart';

class MyTicketsTab extends StatelessWidget {
  final AppUser user;

  /// Optional injection point (tests / previews). Leave null in the app.
  final FirestoreService? service;

  const MyTicketsTab({super.key, required this.user, this.service});

  @override
  Widget build(BuildContext context) {
    final svc = service ?? FirestoreService();
    return StreamBuilder<List<ReservationModel>>(
      stream: svc.streamReservations(),
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final all = snap.data ?? [];
        final mine = all
            .where((r) => r.passengerUid == user.uid)
            .toList()
          ..sort((a, b) => b.timestamp.compareTo(a.timestamp));

        if (mine.isEmpty) {
          return const EmptyState(
            icon: Icons.receipt_long_outlined,
            title: 'No bookings yet',
            message:
                'When you book a seat from the Dashboard, it will appear here.',
          );
        }

        // Count by status for the header summary
        final pending =
            mine.where((r) => !r.cancelled && !r.driverAccepted).length;
        final accepted =
            mine.where((r) => !r.cancelled && r.driverAccepted).length;
        final declined = mine.where((r) => r.cancelled).length;

        return Column(
          children: [
            // ---------- Summary header ----------
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              color: AppColors.surface,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'My Bookings',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Track your reservation status in real time',
                    style: TextStyle(
                        fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _summaryChip(
                          Icons.hourglass_top,
                          '$pending Pending',
                          AppColors.warning),
                      const SizedBox(width: 6),
                      _summaryChip(Icons.check_circle,
                          '$accepted Accepted', AppColors.success),
                      const SizedBox(width: 6),
                      _summaryChip(
                          Icons.cancel, '$declined Declined', AppColors.danger),
                    ],
                  ),
                ],
              ),
            ),

            // ---------- List ----------
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: mine.length,
                itemBuilder: (_, i) {
                  final r = mine[i];
                  return _TicketStatusCard(
                    reservation: r,
                    user: user,
                    service: svc,
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _summaryChip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ====================================================================
//  Status card for a single reservation
// ====================================================================
class _TicketStatusCard extends StatelessWidget {
  final ReservationModel reservation;
  final AppUser user;
  final FirestoreService service;

  const _TicketStatusCard({
    required this.reservation,
    required this.user,
    required this.service,
  });

  /// The passenger cancels his own booking.
  ///
  /// * frees the seats on the bus (cancelReservation does that),
  /// * adds a strike when the bus personnel had already accepted it,
  /// * removes the "I'm waiting" pin so the driver's map is not left showing a
  ///   passenger who is no longer travelling.
  Future<void> _cancel(BuildContext context) async {
    final r = reservation;
    final confirmed = await showConfirmDialog(
      context,
      title: 'Cancel booking?',
      message: r.driverAccepted
          ? 'The bus personnel already accepted this booking. Cancelling will '
              'add a strike to your account.'
          : 'Your seats will be released back to the bus. No strike will be '
              'added.',
      confirmLabel: 'Cancel Booking',
      confirmColor: AppColors.danger,
      icon: Icons.cancel_outlined,
    );
    if (!confirmed) return;

    try {
      await service.cancelReservation(r.id, addStrike: r.driverAccepted);
      // Best effort: stop sharing this position, the trip is off.
      try {
        await PassengerLocationService()
            .stopWaiting(uid: user.uid, busId: r.busId);
      } catch (_) {}
      if (!context.mounted) return;
      ToastHelper.show(
        context,
        r.driverAccepted
            ? 'Booking cancelled — a strike was added'
            : 'Booking cancelled — seats released',
        type: r.driverAccepted ? ToastType.warning : ToastType.success,
      );
    } catch (e) {
      if (!context.mounted) return;
      ToastHelper.show(context, 'Could not cancel: $e', type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = reservation;

    // Determine status
    final isDeclined = r.cancelled;
    final isAccepted = !r.cancelled && r.driverAccepted;
    final isPending = !r.cancelled && !r.driverAccepted;

    final (statusLabel, statusColor, statusIcon) = isDeclined
        ? ('DECLINED', AppColors.danger, Icons.cancel)
        : isAccepted
            ? ('ACCEPTED', AppColors.success, Icons.check_circle)
            : ('PENDING', AppColors.warning, Icons.hourglass_top);

    final seatLabel = r.seatNumbers.isNotEmpty
        ? 'Seat${r.seatNumbers.length > 1 ? "s" : ""} #${r.seatNumbers.join(", #")}'
        : '${r.seats} seat(s)';

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isPending
              ? AppColors.warning.withValues(alpha: 0.4)
              : isAccepted
                  ? AppColors.success.withValues(alpha: 0.4)
                  : AppColors.danger.withValues(alpha: 0.4),
          width: 1.4,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => MyTicketScreen(reservation: r),
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ---------- Top: plate + status badge ----------
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        r.busPlate,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.15),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: statusColor.withValues(alpha: 0.5)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 12, color: statusColor),
                          const SizedBox(width: 4),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: statusColor,
                              letterSpacing: 0.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  r.busRoute,
                  style: const TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 10),

                // ---------- Seats + Fare ----------
                Row(
                  children: [
                    Expanded(
                      child: _infoRow(
                        Icons.event_seat,
                        seatLabel,
                      ),
                    ),
                    Text(
                      '₱${r.fare.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // ---------- From → To ----------
                Row(
                  children: [
                    const Icon(Icons.arrow_forward,
                        size: 13, color: AppColors.textSecondary),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        '${r.fromBarangay} → ${r.toBarangay}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // ---------- Timestamp ----------
                Row(
                  children: [
                    const Icon(Icons.access_time,
                        size: 13, color: AppColors.textSecondary),
                    const SizedBox(width: 4),
                    Text(
                      'Booked ${DateFormat.yMMMd().add_jm().format(r.timestamp)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),

                // ---------- Status message for pending ----------
                if (isPending) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: AppColors.warning.withValues(alpha: 0.3)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline,
                            size: 14, color: AppColors.warning),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Waiting for the bus personnel to accept your booking...',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.warning,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // ---------- Accepted message ----------
                if (isAccepted) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: AppColors.success.withValues(alpha: 0.3)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.check_circle,
                            size: 14, color: AppColors.success),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Your booking is confirmed! Show the reference on the ticket when boarding.',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.success,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // ---------- Declined message ----------
                if (isDeclined) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                          color: AppColors.danger.withValues(alpha: 0.3)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.cancel,
                            size: 14, color: AppColors.danger),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'This booking was declined by the bus personnel. Your seats were released — you can book again from the Dashboard.',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.danger,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // ---------- Share my location with the bus crew ----------
                // Only for a booking that still stands: nobody waits for a bus
                // they already cancelled.
                if (!isDeclined) ...[
                  const SizedBox(height: 12),
                  WaitingToggle(user: user, reservation: r),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _cancel(context),
                      icon: const Icon(Icons.cancel_outlined, size: 18),
                      label: const Text('Cancel booking'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.danger,
                        side: BorderSide(
                            color: AppColors.danger.withValues(alpha: 0.6)),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 14, color: AppColors.textSecondary),
        const SizedBox(width: 4),
        Text(
          text,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}