import 'package:flutter/material.dart';

import '../../services/firestore_service.dart';
import '../../widgets/stat_card.dart';

/// Admin overview: four counters.
///
/// ROUND-9b: the four cards used to sit in a `GridView.count(childAspectRatio:
/// 1.3)`. A fixed ratio means a fixed height, so on a wide screen each card was
/// much taller than its contents and the number + label stayed at the top with
/// a big empty area underneath (the "text is not middle" report).
///
/// The grid is now two rows of cards that size themselves to their content
/// (`IntrinsicHeight` + `Expanded` + stretch), exactly like the passenger
/// dashboard, and [StatCard] centres its content inside whatever height it is
/// given. No fixed ratio also means no overflow when the system font is large.
class StatsTab extends StatelessWidget {
  const StatsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final svc = FirestoreService();
    return StreamBuilder(
      stream: svc.streamBuses(),
      builder: (context, busSnap) {
        return StreamBuilder(
          stream: svc.streamReservations(),
          builder: (context, resSnap) {
            return StreamBuilder(
              stream: svc.streamPickups(),
              builder: (context, pickSnap) {
                final busCount = (busSnap.data ?? []).length;
                final resCount =
                    (resSnap.data ?? []).where((r) => !r.cancelled).length;
                final pickPending = (pickSnap.data ?? [])
                    .where((p) => p.status == 'pending')
                    .length;

                return ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    _StatRow(
                      left: StatCard(
                        icon: Icons.directions_bus,
                        value: '$busCount',
                        label: 'Total Buses',
                      ),
                      right: StatCard(
                        icon: Icons.confirmation_num,
                        value: '$resCount',
                        label: 'Active Bookings',
                      ),
                    ),
                    const SizedBox(height: 12),
                    _StatRow(
                      left: StatCard(
                        icon: Icons.handshake,
                        value: '$pickPending',
                        label: 'Pending Pickups',
                      ),
                      right: const StatCard(
                        icon: Icons.map,
                        value: '9',
                        label: 'Municipalities',
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }
}

/// Two equal-height cards side by side, each only as tall as its own content.
class _StatRow extends StatelessWidget {
  const _StatRow({required this.left, required this.right});

  final Widget left;
  final Widget right;

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: left),
          const SizedBox(width: 12),
          Expanded(child: right),
        ],
      ),
    );
  }
}
