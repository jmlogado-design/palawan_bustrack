import 'package:flutter/material.dart';

import '../../models/bus_model.dart';
import '../../models/bus_type.dart';
import '../../models/seat_map.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../widgets/seat_grid.dart';
import '../../widgets/toast_helper.dart';

class SeatEditorScreen extends StatefulWidget {
  final BusModel bus;
  const SeatEditorScreen({super.key, required this.bus});

  @override
  State<SeatEditorScreen> createState() => _SeatEditorScreenState();
}

class _SeatEditorScreenState extends State<SeatEditorScreen> {
  final _svc = FirestoreService();
  late SeatMap _workingMap;
  bool _saving = false;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _workingMap = widget.bus.seatMap;
  }

  Future<void> _toggleSeat(SeatPosition seat) async {
    final key = seat.number.toString();
    final currentOwner = _workingMap.assignments[key] ?? '';

    if (currentOwner.isNotEmpty && currentOwner != 'walkin') {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape:
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Override booking?',
              style: TextStyle(fontWeight: FontWeight.w800)),
          content: Text(
              'Seat ${seat.number} is already booked by a passenger. Mark it as free?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.warning,
                foregroundColor: Colors.white,
              ),
              child: const Text('Override'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    setState(() {
      if (currentOwner.isEmpty) {
        _workingMap = _workingMap.withSeat(key, 'walkin');
      } else {
        _workingMap = _workingMap.withSeat(key, '');
      }
      _dirty = true;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await _svc.updateSeatMap(widget.bus.id, _workingMap);
      if (mounted) {
        ToastHelper.show(context, 'Seat map saved',
            type: ToastType.success);
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) {
        ToastHelper.show(context, 'Save failed: $e',
            type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<bool> _confirmDiscard() async {
    if (!_dirty) return true;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Discard changes?',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content:
        const Text('You have unsaved seat changes. Discard them?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep editing'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final occupied = _workingMap.occupiedCount;
    final capacity = widget.bus.capacity;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        if (await _confirmDiscard()) {
          if (context.mounted) Navigator.pop(context);
        }
      },
      child: Scaffold(
        backgroundColor: AppColors.bgDark,
        appBar: AppBar(
          title: const Text('Seat Map Editor'),
          backgroundColor: AppColors.primary,
          foregroundColor: Colors.white,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () async {
              if (await _confirmDiscard()) {
                if (context.mounted) Navigator.pop(context);
              }
            },
          ),
        ),
        body: Column(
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
                      Flexible(
                        child: Text(
                          widget.bus.plate,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primary.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          widget.bus.busType.shortBadge,
                          style: const TextStyle(
                            fontSize: 10,
                            color: AppColors.primary,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.warning.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.touch_app,
                            size: 16, color: AppColors.warning),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Tap a seat to toggle. Free → Walk-in → Free.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.warning,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  // Wrap, not Row: with a large system font these chips are
                  // 60 px wider than a 320 dp screen.
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _chip(Icons.event_seat, '$occupied / $capacity',
                          AppColors.primary),
                      _chip(
                        Icons.free_cancellation,
                        '${capacity - occupied} free',
                        AppColors.success,
                      ),
                    ],
                  ),
                ],
              ),
            ),

            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: SeatGrid(
                  busType: widget.bus.busType,
                  seatMap: _workingMap,
                  currentUid: '',
                  selectedSeats: const {},
                  mode: SeatMode.driver,
                  onTap: _toggleSeat,
                ),
              ),
            ),

            Container(
              padding:
              const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
              color: AppColors.surface,
              child: const SeatLegend(showWalkIn: true),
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
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _saving || !_dirty ? null : _save,
                    icon: _saving
                        ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        color: AppColors.surface,
                        strokeWidth: 2,
                      ),
                    )
                        : const Icon(Icons.save, size: 20),
                    label: Text(
                      _saving
                          ? 'Saving...'
                          : _dirty
                          ? 'Save Seat Map'
                          : 'No changes',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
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
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _chip(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}