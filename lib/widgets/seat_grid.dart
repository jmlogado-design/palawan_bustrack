import 'package:flutter/material.dart';

import '../models/bus_type.dart';
import '../models/seat_map.dart';
import '../utils/constants.dart';

enum SeatMode { passenger, driver }

class SeatGrid extends StatelessWidget {
  final BusType busType;
  final SeatMap seatMap;
  final String currentUid;
  final Set<String> selectedSeats;
  final SeatMode mode;
  final ValueChanged<SeatPosition>? onTap;

  const SeatGrid({
    super.key,
    required this.busType,
    required this.seatMap,
    required this.currentUid,
    this.selectedSeats = const {},
    this.mode = SeatMode.passenger,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final layout = SeatLayoutBuilder.buildLayout(busType);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          margin: const EdgeInsets.only(bottom: 20),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
          decoration: BoxDecoration(
            color: AppColors.primary.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(
              color: AppColors.primary.withValues(alpha: 0.4),
              width: 1.5,
            ),
          ),
          child: const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.directions_bus, size: 16, color: AppColors.primary),
              SizedBox(width: 6),
              Text(
                'FRONT OF BUS',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                  letterSpacing: 1,
                ),
              ),
            ],
          ),
        ),
        ...layout.map((row) {
          final isBack = row.any((s) => s?.isBackBench ?? false);
          return Padding(
            padding: EdgeInsets.only(bottom: isBack ? 8 : 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: row.map((seat) {
                if (seat == null) return const SizedBox(width: 24);
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  child: _SeatTile(
                    seat: seat,
                    state: _stateFor(seat, currentUid, seatMap, selectedSeats),
                    onTap: onTap == null ? null : () => onTap!(seat),
                  ),
                );
              }).toList(),
            ),
          );
        }),
        if (busType != BusType.ordinary)
          Container(
            margin: const EdgeInsets.only(top: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: AppColors.divider,
              borderRadius: BorderRadius.circular(20),
            ),
            child: const Text(
              'BACK BENCH',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w700,
                color: AppColors.textSecondary,
                letterSpacing: 1,
              ),
            ),
          ),
      ],
    );
  }

  SeatState _stateFor(
      SeatPosition seat,
      String uid,
      SeatMap map,
      Set<String> selected,
      ) {
    final seatKey = seat.number.toString();
    if (map.isMine(seatKey, uid)) return SeatState.mine;
    if (map.isWalkIn(seatKey)) return SeatState.walkIn;
    if (map.isOccupied(seatKey)) return SeatState.occupied;
    if (selected.contains(seatKey)) return SeatState.selected;
    return SeatState.free;
  }
}

enum SeatState { free, occupied, walkIn, mine, selected }

class _SeatTile extends StatelessWidget {
  final SeatPosition seat;
  final SeatState state;
  final VoidCallback? onTap;

  const _SeatTile({
    required this.seat,
    required this.state,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = _colors();

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 42,
        height: 46,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: border, width: 1.8),
          boxShadow: state == SeatState.selected || state == SeatState.mine
              ? [
            BoxShadow(
              color: bg.withValues(alpha: 0.5),
              blurRadius: 10,
              spreadRadius: 1,
            ),
          ]
              : null,
        ),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              top: 4,
              left: 8,
              right: 8,
              child: Container(
                height: 3,
                decoration: BoxDecoration(
                  color: fg.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                '${seat.number}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: fg,
                ),
              ),
            ),
            if (state == SeatState.walkIn)
              Positioned(
                  bottom: 4,
                  child: Icon(Icons.person, size: 10, color: fg))
            else if (state == SeatState.mine)
              Positioned(
                  bottom: 4,
                  child: Icon(Icons.check_circle, size: 10, color: fg)),
          ],
        ),
      ),
    );
  }

  (Color bg, Color fg, Color border) _colors() {
    switch (state) {
      case SeatState.free:
        return (Colors.white, AppColors.textPrimary, AppColors.primary);
      case SeatState.occupied:
        return (AppColors.skyBlue, AppColors.textPrimary, AppColors.skyBlue);
      case SeatState.walkIn:
        return (
        AppColors.warning.withValues(alpha: 0.20),
        AppColors.warning,
        AppColors.warning,
        );
      case SeatState.mine:
        return (AppColors.success, Colors.white, AppColors.success);
      case SeatState.selected:
        return (AppColors.primary, Colors.white, AppColors.primary);
    }
  }
}

class SeatLegend extends StatelessWidget {
  final bool showWalkIn;
  const SeatLegend({super.key, this.showWalkIn = false});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 16,
      runSpacing: 10,
      children: [
        _legendItem(Colors.white, AppColors.primary, 'Free'),
        _legendItem(AppColors.skyBlue, AppColors.skyBlue, 'Occupied'),
        if (showWalkIn)
          _legendItem(AppColors.warning.withValues(alpha: 0.20),
              AppColors.warning, 'Walk-in'),
        _legendItem(AppColors.primary, AppColors.primary, 'Selected'),
        _legendItem(AppColors.success, AppColors.success, 'Yours'),
      ],
    );
  }

  Widget _legendItem(Color bg, Color border, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 18,
          height: 18,
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(color: border, width: 1.6),
          ),
        ),
        const SizedBox(width: 6),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}