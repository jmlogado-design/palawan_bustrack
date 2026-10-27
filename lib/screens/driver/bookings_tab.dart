import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/bus_model.dart';
import '../../models/reservation_model.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/toast_helper.dart';

class BookingsTab extends StatelessWidget {
  final AppUser user;
  const BookingsTab({super.key, required this.user});

  @override
  Widget build(BuildContext context) {
    final svc = FirestoreService();
    return StreamBuilder<List<BusModel>>(
      stream: svc.streamBuses(),
      builder: (context, busSnap) {
        if (busSnap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final myBus = (busSnap.data ?? [])
            .where((b) => b.driverUsername == user.username)
            .toList();

        if (myBus.isEmpty) {
          return const EmptyState(
            icon: Icons.directions_bus_outlined,
            title: 'No bus assigned',
            message:
            'Once an admin assigns you a bus, its bookings will appear here.',
          );
        }

        final bus = myBus.first;

        return StreamBuilder<List<ReservationModel>>(
          stream: svc.streamReservationsForBus(bus.id),
          builder: (context, resSnap) {
            if (resSnap.connectionState == ConnectionState.waiting) {
              return const Center(child: CircularProgressIndicator());
            }

            final bookings = resSnap.data ?? [];

            if (bookings.isEmpty) {
              return EmptyState(
                icon: Icons.event_note_outlined,
                title: 'No bookings yet',
                message:
                'New reservations for ${bus.plate} will show up here.',
              );
            }

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: bookings.length,
              itemBuilder: (_, i) {
                final r = bookings[i];
                final seatLabel = r.seatNumbers.isNotEmpty
                    ? 'Seat${r.seatNumbers.length > 1 ? "s" : ""} #${r.seatNumbers.join(", #")}'
                    : '${r.seats} seat(s)';

                return Container(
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
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 15,
                                color: AppColors.textPrimary,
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
                      const SizedBox(height: 12),

                      // Accept / Decline buttons
                      if (!r.driverAccepted)
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final confirmed = await showConfirmDialog(
                                    context,
                                    title: 'Decline this booking?',
                                    message:
                                    'Decline ${r.passengerName}\'s reservation? The seats ($seatLabel) will be released back to the bus and the passenger will need to rebook.',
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

                                  if (context.mounted) {
                                    ToastHelper.show(
                                      context,
                                      'Booking declined — seats freed',
                                      type: ToastType.warning,
                                    );
                                  }
                                },
                                icon: const Icon(Icons.cancel_outlined,
                                    size: 16),
                                label: const Text('Decline'),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppColors.danger,
                                  side: const BorderSide(
                                      color: AppColors.danger, width: 1.4),
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: ElevatedButton.icon(
                                onPressed: () async {
                                  final confirmed = await showConfirmDialog(
                                    context,
                                    title: 'Accept this booking?',
                                    message:
                                    'Confirm ${r.passengerName}\'s reservation ($seatLabel)?',
                                    confirmLabel: 'Accept',
                                    confirmColor: AppColors.success,
                                    icon: Icons.check_circle,
                                  );
                                  if (!confirmed) return;

                                  await svc.acceptReservation(r.id);

                                  if (context.mounted) {
                                    ToastHelper.show(
                                      context,
                                      'Booking accepted!',
                                      type: ToastType.success,
                                    );
                                  }
                                },
                                icon: const Icon(Icons.check, size: 16),
                                label: const Text('Accept'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.success,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(
                                      vertical: 10),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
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
}