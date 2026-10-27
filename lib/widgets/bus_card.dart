// lib/widgets/bus_card.dart — REPLACEMENT FILE (same path, same name)
//
// ROUND-6 FIX — "a RenderFlex overflowed".
// Two rows in this card could not shrink:
//   * "Available seats .......... 12/45" — the label took its full intrinsic
//     width, so at 320 dp (or with a larger system font) the row was ~30 px
//     wider than the card;
//   * "Departure: <label>" — same problem on the left-hand words.
// Both labels are now Flexible + ellipsized, so the row always fits while the
// numbers keep their space.

import 'package:flutter/material.dart';
import '../models/bus_model.dart';
import '../models/bus_type.dart';
import '../utils/constants.dart';

class BusCard extends StatelessWidget {
  final BusModel bus;
  final VoidCallback? onBook;
  final bool hasExistingBooking;

  const BusCard({
    super.key,
    required this.bus,
    this.onBook,
    this.hasExistingBooking = false,
  });

  @override
  Widget build(BuildContext context) {
    final hasDriver = bus.driverUsername.trim().isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.08),
            blurRadius: 16,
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
                  bus.plate,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
              ),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: AppColors.skyBlue,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.3),
                  ),
                ),
                child: Text(
                  bus.busType.shortBadge,
                  style: const TextStyle(
                    fontSize: 10,
                    color: AppColors.primaryDeep,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.3,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            bus.route,
            style: const TextStyle(
              fontSize: 13,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                hasDriver ? Icons.person_outline : Icons.person_off_outlined,
                size: 14,
                color: hasDriver ? AppColors.success : AppColors.danger,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  hasDriver
                      ? 'Driver: ${bus.driverUsername}'
                      : 'Not Assigned',
                  style: TextStyle(
                    color: hasDriver
                        ? AppColors.textPrimary
                        : AppColors.danger,
                    fontSize: 12,
                    fontWeight: hasDriver
                        ? FontWeight.w600
                        : FontWeight.w700,
                  ),
                ),
              ),
              const Icon(Icons.place_outlined,
                  size: 14, color: AppColors.textSecondary),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  bus.nextStop,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AppColors.textSecondary, fontSize: 12),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: bus.departureTime != null
                  ? AppColors.skyBlue
                  : AppColors.surfaceLight,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: bus.departureTime != null
                    ? AppColors.primary.withValues(alpha: 0.3)
                    : AppColors.border,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.schedule,
                  size: 16,
                  color: bus.departureTime != null
                      ? AppColors.primary
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                const Flexible(
                  child: Text(
                    'Departure:',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    bus.departureTime != null
                        ? bus.departureLabel
                        : 'Not scheduled',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: bus.departureTime != null
                          ? AppColors.primaryDeep
                          : AppColors.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              // Flexible + ellipsis: with a large font (or a 320 dp phone) the
              // label used to push this row ~30 px past the card edge.
              const Flexible(
                child: Text(
                  'Available seats',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: AppColors.textPrimary),
                ),
              ),
              const Spacer(),
              Text(
                '${bus.available}/${bus.capacity}',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.success,
                ),
              ),
            ],
          ),
          if (onBook != null && bus.available > 0) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: onBook,
                icon: Icon(
                  hasExistingBooking
                      ? Icons.add_circle_outline
                      : Icons.event_seat,
                  size: 18,
                ),
                label: Text(
                  hasExistingBooking ? 'Book Another Seat' : 'Book Now',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}