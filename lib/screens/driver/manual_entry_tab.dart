import 'package:flutter/material.dart';

import '../../models/bus_model.dart';
import '../../models/seat_map.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/seat_grid.dart';
import '../../widgets/toast_helper.dart';

class ManualEntryTab extends StatefulWidget {
  final AppUser user;
  const ManualEntryTab({super.key, required this.user});

  @override
  State<ManualEntryTab> createState() => _ManualEntryTabState();
}

class _ManualEntryTabState extends State<ManualEntryTab> {
  final _svc = FirestoreService();
  final Set<String> _selectedSeats = {};
  bool _saving = false;
  BusModel? _myBus;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadBus();
  }

  Future<void> _loadBus() async {
    try {
      final buses = await _svc.getAllBuses();
      final mine =
      buses.where((b) => b.driverUsername == widget.user.username).toList();
      if (!mounted) return;
      setState(() {
        _myBus = mine.isEmpty ? null : mine.first;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  void _toggleSeat(SeatPosition seat) {
    final key = seat.number.toString();
    final bus = _myBus;
    if (bus == null) return;

    if (bus.seatMap.isOccupied(key) && !bus.seatMap.isMine(key, widget.user.uid)) {
      ToastHelper.show(context, 'Seat ${seat.number} is already taken',
          type: ToastType.warning);
      return;
    }

    setState(() {
      if (_selectedSeats.contains(key)) {
        _selectedSeats.remove(key);
      } else {
        _selectedSeats.add(key);
      }
    });
  }

  Future<void> _saveWalkIn() async {
    if (_myBus == null) return;
    if (_selectedSeats.isEmpty) {
      ToastHelper.show(context, 'Tap at least one seat to mark it as occupied',
          type: ToastType.warning);
      return;
    }

    setState(() => _saving = true);

    try {
      var updatedMap = _myBus!.seatMap;
      for (final seat in _selectedSeats) {
        updatedMap = updatedMap.withSeat(seat, 'walkin');
      }

      await _svc.updateSeatMap(_myBus!.id, updatedMap);

      if (!mounted) return;
      setState(() {
        _saving = false;
        _selectedSeats.clear();
      });

      ToastHelper.show(
        context,
        'Walk-in added · ${updatedMap.occupiedCount}/${_myBus!.capacity} seats occupied',
        type: ToastType.success,
      );

      await _loadBus();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ToastHelper.show(context, 'Failed: $e', type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_myBus == null) {
      return const EmptyState(
        icon: Icons.directions_bus_outlined,
        title: 'No Bus Assigned',
        message: 'Contact admin to assign you a bus.',
      );
    }

    final bus = _myBus!;
    final occupied = bus.capacity - bus.available;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          color: AppColors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.touch_app,
                      color: AppColors.primary, size: 24),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Manual Walk-in Entry',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${bus.plate} · ${bus.route}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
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
                    child: _stat(Icons.check_circle,
                        '${_selectedSeats.length}', 'Selected',
                        AppColors.primary),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.skyBlue.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                      color: AppColors.primary.withValues(alpha: 0.3)),
                ),
                child: const Row(
                  children: [
                    Icon(Icons.info_outline,
                        size: 14, color: AppColors.primary),
                    SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Tap the seats the walk-in passengers are sitting in.',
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
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(vertical: 20),
            child: SeatGrid(
              busType: bus.busType,
              seatMap: bus.seatMap,
              currentUid: widget.user.uid,
              selectedSeats: _selectedSeats,
              mode: SeatMode.driver,
              onTap: _toggleSeat,
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          color: AppColors.surface,
          child: const SeatLegend(showWalkIn: true),
        ),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                if (_selectedSeats.isNotEmpty)
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => setState(() => _selectedSeats.clear()),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.textSecondary,
                        side: const BorderSide(color: AppColors.border),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      child: const Text('Clear'),
                    ),
                  ),
                if (_selectedSeats.isNotEmpty) const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: (_saving || _selectedSeats.isEmpty)
                        ? null
                        : _saveWalkIn,
                    icon: _saving
                        ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2),
                    )
                        : const Icon(Icons.save, size: 18),
                    label: Text(
                      _saving
                          ? 'Saving...'
                          : _selectedSeats.isEmpty
                          ? 'Select seats above'
                          : 'Mark ${_selectedSeats.length} seat(s) as Walk-in',
                      style: const TextStyle(
                          fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: AppColors.surfaceLight,
                      disabledForegroundColor: AppColors.textMuted,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _stat(IconData icon, String value, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.surfaceSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
                fontSize: 18, fontWeight: FontWeight.w800, color: color),
          ),
          Text(label,
              style: const TextStyle(
                  fontSize: 10, color: AppColors.textSecondary)),
        ],
      ),
    );
  }
}