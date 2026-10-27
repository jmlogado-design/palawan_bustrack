import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/reservation_model.dart';
import '../../utils/constants.dart';

class DriverTicketScreen extends StatelessWidget {
  final ReservationModel reservation;
  const DriverTicketScreen({super.key, required this.reservation});

  @override
  Widget build(BuildContext context) {
    final r = reservation;

    return Scaffold(
      backgroundColor: AppColors.bgDark,
      appBar: AppBar(
        title: const Text('Ticket'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Container(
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
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(
                  gradient: AppGradients.primary,
                  borderRadius:
                  BorderRadius.vertical(top: Radius.circular(20)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.person,
                            color: AppColors.surface, size: 20),
                        const SizedBox(width: 8),
                        const Text(
                          'Passenger Ticket',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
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
                            r.driverAccepted ? 'ACCEPTED' : 'PENDING',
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
                    const SizedBox(height: 12),
                    Text(
                      r.passengerName,
                      style: const TextStyle(
                        color: AppColors.surface,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _row(Icons.directions_bus, 'Bus', r.busPlate),
                    const SizedBox(height: 12),
                    _row(Icons.route, 'Route', r.busRoute),
                    const SizedBox(height: 12),
                    _row(Icons.confirmation_num, 'Seat${r.seatNumbers.length > 1 ? "s" : ""}',
                        r.seatNumbers.isEmpty
                            ? '—'
                            : '#${r.seatNumbers.join(", #")}'),
                    const SizedBox(height: 12),
                    _row(Icons.flight_takeoff, 'From',
                        r.from.isEmpty ? '—' : r.from),
                    const SizedBox(height: 12),
                    _row(Icons.flight_land, 'To',
                        r.to.isEmpty ? '—' : r.to),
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
                    const SizedBox(height: 20),
                    const Divider(height: 1),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'REF: ',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.2,
                          ),
                        ),
                        Text(
                          r.id.substring(0, 8).toUpperCase(),
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                            letterSpacing: 1.5,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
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
          width: 70,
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