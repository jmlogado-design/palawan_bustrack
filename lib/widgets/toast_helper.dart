import 'package:flutter/material.dart';
import '../utils/constants.dart';

enum ToastType { info, success, warning, error }

class ToastHelper {
  static void show(BuildContext context, String message, {ToastType type = ToastType.info}) {
    final colors = {
      ToastType.info: AppColors.primary,
      ToastType.success: AppColors.success,
      ToastType.warning: AppColors.warning,
      ToastType.error: AppColors.danger,
    };
    final icons = {
      ToastType.info: Icons.info_outline,
      ToastType.success: Icons.check_circle_outline,
      ToastType.warning: Icons.warning_amber_rounded,
      ToastType.error: Icons.error_outline,
    };

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icons[type], color: Colors.white),
            const SizedBox(width: 12),
            Expanded(child: Text(message)),
          ],
        ),
        backgroundColor: colors[type],
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
      ),
    );
  }
}