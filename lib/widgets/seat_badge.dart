import 'package:flutter/material.dart';
import '../models/bus_model.dart';
import '../utils/constants.dart';

class SeatBadge extends StatelessWidget {
  final BusModel bus;
  const SeatBadge({super.key, required this.bus});

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (bus.seatStatus) {
      SeatStatus.full => ('FULL', AppColors.danger),
      SeatStatus.limited => ('LIMITED', AppColors.warning),
      SeatStatus.available => ('AVAILABLE', AppColors.success),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color, width: 1.2),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}