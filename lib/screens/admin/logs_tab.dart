import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';

class LogsTab extends StatelessWidget {
  const LogsTab({super.key});

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: FirestoreService().streamLogs(),
      builder: (context, snap) {
        final logs = snap.data ?? [];
        if (logs.isEmpty) {
          return const Center(child: Text('No activity yet'));
        }
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: logs.length,
          itemBuilder: (_, i) {
            final log = logs[i];
            final ts = DateTime.tryParse(log['timestamp'] ?? '') ?? DateTime.now();
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.divider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(log['action'] ?? '',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(DateFormat.yMMMd().add_jm().format(ts),
                      style: const TextStyle(
                          fontSize: 12, color: AppColors.textSecondary)),
                ],
              ),
            );
          },
        );
      },
    );
  }
}