import 'package:flutter/material.dart';

import '../../models/bus_model.dart';
import '../../models/bus_type.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../utils/palawan_routes.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/seat_grid.dart';

class RoutesTab extends StatefulWidget {
  const RoutesTab({super.key});

  @override
  State<RoutesTab> createState() => _RoutesTabState();
}

class _RoutesTabState extends State<RoutesTab> {
  final _svc = FirestoreService();
  String _selectedRoute = PalawanRoutes.ppcToBataraza;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          color: AppColors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Available Seats',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'View which seats are free before booking',
                style:
                TextStyle(fontSize: 12, color: AppColors.textSecondary),
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _selectedRoute,
                    isExpanded: true,
                    dropdownColor: AppColors.surface,
                    icon: const Icon(Icons.keyboard_arrow_down,
                        color: AppColors.primary),
                    style: const TextStyle(
                      color: AppColors.textPrimary,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                    items: PalawanRoutes.all
                        .map((r) => DropdownMenuItem(
                      value: r,
                      child: Row(
                        children: [
                          const Icon(Icons.route,
                              size: 18, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(r,
                                overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ))
                        .toList(),
                    onChanged: (v) => setState(
                            () => _selectedRoute = v ?? _selectedRoute),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: StreamBuilder<List<BusModel>>(
            stream: _svc.streamBuses(),
            builder: (context, snap) {
              if (snap.connectionState == ConnectionState.waiting) {
                return const Center(child: CircularProgressIndicator());
              }

              final allBuses = snap.data ?? [];
              final buses = allBuses
                  .where((b) =>
              b.routeName == _selectedRoute &&
                  b.driverUsername.isNotEmpty)
                  .toList();

              if (buses.isEmpty) {
                return const EmptyState(
                  icon: Icons.event_seat_outlined,
                  title: 'No buses available',
                  message:
                  'No buses are currently assigned to this route direction.',
                );
              }

              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: buses.length,
                itemBuilder: (_, i) => _BusSeatCard(
                  bus: buses[i],
                  routeDirection: _selectedRoute,
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _BusSeatCard extends StatefulWidget {
  final BusModel bus;
  final String routeDirection;

  const _BusSeatCard({
    required this.bus,
    required this.routeDirection,
  });

  @override
  State<_BusSeatCard> createState() => _BusSeatCardState();
}

class _BusSeatCardState extends State<_BusSeatCard> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final bus = widget.bus;
    final occupied = bus.capacity - bus.available;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            bus.plate,
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              color: AppColors.primary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            bus.route,
                            style: const TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: AppColors.skyBlue,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.3)),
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
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: _stat(Icons.event_seat, '${bus.available}',
                          'Available', AppColors.success),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _stat(Icons.block, '$occupied', 'Occupied',
                          AppColors.danger),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _stat(Icons.directions_bus, '${bus.capacity}',
                          'Capacity', AppColors.primary),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: bus.capacity == 0
                        ? 0
                        : bus.available / bus.capacity,
                    minHeight: 6,
                    backgroundColor: AppColors.danger.withValues(alpha: 0.15),
                    valueColor:
                    const AlwaysStoppedAnimation(AppColors.success),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () => setState(() => _expanded = !_expanded),
                    icon: Icon(
                      _expanded
                          ? Icons.keyboard_arrow_up
                          : Icons.keyboard_arrow_down,
                      size: 18,
                    ),
                    label: Text(
                        _expanded ? 'Hide Seat Layout' : 'Show Seat Layout'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primary,
                      side: const BorderSide(
                          color: AppColors.primary, width: 1.4),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (_expanded)
            Container(
              width: double.infinity,
              padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 20),
              decoration: const BoxDecoration(
                color: AppColors.surfaceSoft,
                borderRadius:
                BorderRadius.vertical(bottom: Radius.circular(20)),
                border: Border(top: BorderSide(color: AppColors.border)),
              ),
              child: Column(
                children: [
                  SeatGrid(
                    busType: bus.busType,
                    seatMap: bus.seatMap,
                    currentUid: '',
                    selectedSeats: const {},
                    mode: SeatMode.passenger,
                    onTap: null,
                  ),
                  const SizedBox(height: 20),
                  const SeatLegend(showWalkIn: true),
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.skyBlue.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.info_outline,
                            size: 14, color: AppColors.primary),
                        SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'To book a seat, go to the Dashboard tab and tap "Check Estimated Fare".',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.primaryDeep,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  Widget _stat(IconData icon, String value, String label, Color color) {
    return Column(
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(height: 4),
        Text(
          value,
          style: TextStyle(
              fontSize: 18, fontWeight: FontWeight.w800, color: color),
        ),
        Text(label,
            style:
            const TextStyle(fontSize: 10, color: AppColors.textSecondary)),
      ],
    );
  }
}