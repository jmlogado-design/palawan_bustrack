import 'package:flutter/material.dart';

import '../utils/constants.dart';

/// The little "Buses / Seats / My Tickets" card on the passenger dashboard and
/// the four counters on the admin Overview tab.
///
/// ROUND-9b FIX — "on some container the text is not middle".
/// The parent (an IntrinsicHeight row, or the old fixed-aspect GridView) gives
/// this card MORE height than its contents need. The Column inside was
/// `mainAxisSize: min` with default start alignment, so the icon, number and
/// label stayed glued to the top-left and everything under them was empty
/// space - the text looked off-centre in its own card.
///
/// Now the whole block is centred on both axes, so the card looks the same
/// whether it is 105 dp or 170 dp tall.
///
/// ROUND-6 FIX (still in force) — "a RenderFlex overflowed".
/// This card never assumes a height: the value and the label shrink/ellipsize,
/// so it fits even at 320 dp with a 1.3x system font.
class StatCard extends StatelessWidget {
  final IconData icon;
  final String value;
  final String label;

  const StatCard({
    super.key,
    required this.icon,
    required this.value,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      // Belt and braces: even if the child ever stops filling the card, the
      // content stays in the middle instead of drifting to a corner.
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        // Centred vertically (the fix) and horizontally, so the icon, number
        // and label form one centred block.
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              gradient: AppGradients.primary,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 18, color: Colors.white),
          ),
          const SizedBox(height: 8),
          // Flexible = "take what is left, never demand more than that".
          // Without it a long value (e.g. a 5-digit ticket count) or a large
          // system font pushes the Column past its height and overflows.
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.center,
              child: Text(
                value,
                maxLines: 1,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
