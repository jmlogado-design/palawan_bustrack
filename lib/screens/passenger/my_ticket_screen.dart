import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/reservation_model.dart';
import '../../utils/constants.dart';

class MyTicketScreen extends StatelessWidget {
  final ReservationModel reservation;
  const MyTicketScreen({super.key, required this.reservation});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bgDark,
      appBar: AppBar(
        title: const Text('My Ticket'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: _TicketCard(reservation: reservation),
      ),
    );
  }
}

class _TicketCard extends StatelessWidget {
  final ReservationModel reservation;
  const _TicketCard({required this.reservation});

  @override
  Widget build(BuildContext context) {
    final r = reservation;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 20,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.all(20),
            decoration: const BoxDecoration(
              gradient: AppGradients.primary,
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.directions_bus,
                        color: AppColors.surface, size: 24),
                    const SizedBox(width: 8),
                    const Text(
                      'Palawan BusTrack',
                      style: TextStyle(
                        color: AppColors.surface,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: r.driverAccepted
                            ? AppColors.success
                            : Colors.white.withValues(alpha: 0.25),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        r.driverAccepted ? 'CONFIRMED' : 'PENDING',
                        style: const TextStyle(
                          color: AppColors.surface,
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  r.busPlate,
                  style: const TextStyle(
                    color: AppColors.surface,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  r.busRoute,
                  style: const TextStyle(
                    color: Colors.white70,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),

          // Body
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _row(Icons.person, 'Passenger', r.passengerName),
                const SizedBox(height: 12),
                _row(Icons.confirmation_num, 'Seat${r.seatNumbers.length > 1 ? "s" : ""}',
                    r.seatNumbers.isEmpty ? '—' : '#${r.seatNumbers.join(", #")}'),
                const SizedBox(height: 12),
                _row(Icons.flight_takeoff, 'From',
                    r.from.isEmpty ? '—' : r.from),
                const SizedBox(height: 12),
                _row(Icons.flight_land, 'To', r.to.isEmpty ? '—' : r.to),
                const SizedBox(height: 12),
                _row(
                  Icons.badge_outlined,
                  'Type',
                  switch (r.passengerType) {
                    'student' => 'Student',
                    'pwd' => 'PWD',
                    'senior' => 'Senior',
                    _ => 'Regular',
                  },
                ),
                const SizedBox(height: 12),
                _row(
                  Icons.payments_outlined,
                  'Fare',
                  '₱${r.fare.toStringAsFixed(2)}',
                ),
                const SizedBox(height: 12),
                _row(
                  Icons.schedule,
                  'Booked',
                  DateFormat.yMMMd().add_jm().format(r.timestamp),
                ),
              ],
            ),
          ),

          // Dotted divider
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: _DashedLine(),
          ),

          // Reference + QR-ish placeholder
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Text(
                  'Booking Reference',
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                    letterSpacing: 1.2,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  r.id.substring(0, 8).toUpperCase(),
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                    letterSpacing: 2,
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Show this reference to the driver or conductor when boarding.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: 10),
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

class _DashedLine extends StatelessWidget {
  const _DashedLine();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final dashWidth = 6.0;
        final dashSpace = 4.0;
        final count = (constraints.maxWidth / (dashWidth + dashSpace)).floor();

        return Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: List.generate(
            count,
                (_) => SizedBox(
              width: dashWidth,
              height: 1.5,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: AppColors.divider,
                  borderRadius: BorderRadius.circular(1),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}