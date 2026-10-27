import 'package:flutter/material.dart';
import '../utils/constants.dart';

/// Small (i) icon that shows a tooltip on tap or hover.
class InfoTooltip extends StatelessWidget {
  final String message;
  final double size;

  const InfoTooltip({super.key, required this.message, this.size = 16});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: message,
      triggerMode: TooltipTriggerMode.tap,
      showDuration: const Duration(seconds: 4),
      decoration: BoxDecoration(
        color: AppColors.textPrimary,
        borderRadius: BorderRadius.circular(10),
      ),
      textStyle: const TextStyle(color: Colors.white, fontSize: 12),
      padding: const EdgeInsets.all(10),
      child: Icon(
        Icons.info_outline,
        size: size,
        color: AppColors.textSecondary,
      ),
    );
  }
}