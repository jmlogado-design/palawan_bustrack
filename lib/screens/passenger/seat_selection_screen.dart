import 'package:flutter/material.dart';

import '../../models/bus_model.dart';
import '../../models/seat_map.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../widgets/seat_grid.dart';
import '../../widgets/toast_helper.dart';
import '../../models/bus_type.dart';

class SeatSelectionScreen extends StatefulWidget {
  final BusModel bus;
  final String passengerUid;
  final int desiredSeats;

  const SeatSelectionScreen({
    super.key,
    required this.bus,
    required this.passengerUid,
    required this.desiredSeats,
  });

  @override
  State<SeatSelectionScreen> createState() => _SeatSelectionScreenState();
}

class _SeatSelectionScreenState extends State<SeatSelectionScreen> {
  final Set<String> _selected = {};
  final _svc = FirestoreService();
  late Stream<BusModel> _busStream;

  @override
  void initState() {
    super.initState();
    // Listen to live updates for this specific bus
    _busStream = _svc.streamSingleBus(widget.bus.id);
  }

  void _toggleSeat(SeatPosition seat, SeatMap liveMap) {
    final key = seat.number.toString();

    // 1. Check if THIS user already booked this seat in a previous transaction
    if (liveMap.isMine(key, widget.passengerUid)) {
      ToastHelper.show(
        context,
        'You already booked seat ${seat.number} on this bus',
        type: ToastType.warning,
      );
      return;
    }

    // 2. Check if someone else took it in real-time
    if (liveMap.isOccupied(key)) {
      ToastHelper.show(
        context,
        'Seat ${seat.number} is already taken',
        type: ToastType.warning,
      );
      return;
    }

    // 3. Toggle selection
    setState(() {
      if (_selected.contains(key)) {
        _selected.remove(key);
      } else {
        if (_selected.length >= widget.desiredSeats) {
          ToastHelper.show(
            context,
            'You can only select ${widget.desiredSeats} seat(s)',
            type: ToastType.warning,
          );
          return;
        }
        _selected.add(key);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final canConfirm = _selected.length == widget.desiredSeats;

    return Scaffold(
      backgroundColor: AppColors.bgDark,
      appBar: AppBar(
        title: const Text('Select Your Seat'),
        backgroundColor: AppColors.primary,
        foregroundColor: Colors.white,
      ),
      body: StreamBuilder<BusModel>(
        stream: _busStream,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final liveBus = snapshot.data ?? widget.bus;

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
                        Text(
                          liveBus.plate,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.skyBlue,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            liveBus.busType.shortBadge,
                            style: const TextStyle(
                              fontSize: 10,
                              color: AppColors.primaryDeep,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      liveBus.route,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withValues(alpha: 0.06),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline,
                              size: 16, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Tap a green seat to select. Pick ${widget.desiredSeats} seat(s).',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textPrimary,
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
                    busType: liveBus.busType,
                    seatMap: liveBus.seatMap,
                    currentUid: widget.passengerUid,
                    selectedSeats: _selected,
                    mode: SeatMode.passenger,
                    onTap: (seat) => _toggleSeat(seat, liveBus.seatMap),
                  ),
                ),
              ),

              Container(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                color: AppColors.surface,
                child: const SeatLegend(showWalkIn: false),
              ),

              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.08),
                      blurRadius: 12,
                      offset: const Offset(0, -4),
                    ),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Selected: ',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              _selected.isEmpty
                                  ? '—'
                                  : _selected
                                  .toList()
                                  .map((s) => '#$s')
                                  .join(', '),
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: AppColors.primary,
                              ),
                            ),
                          ),
                          Text(
                            '${_selected.length}/${widget.desiredSeats}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: canConfirm
                                  ? AppColors.success
                                  : AppColors.warning,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: canConfirm
                              ? () => Navigator.pop(context, _selected.toList())
                              : null,
                          icon: const Icon(Icons.check_circle, size: 20),
                          label: Text(
                            canConfirm
                                ? 'Confirm Seat${_selected.length > 1 ? "s" : ""}'
                                : 'Select ${widget.desiredSeats - _selected.length} more',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.success,
                            foregroundColor: Colors.white,
                            disabledBackgroundColor: AppColors.divider,
                            disabledForegroundColor: AppColors.textSecondary,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}