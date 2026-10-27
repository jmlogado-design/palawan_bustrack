import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../models/bus_model.dart';
import '../../models/reservation_model.dart';
import '../../models/user_model.dart';
import '../../services/fare_service.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../utils/palawan_routes.dart';
import '../../widgets/bus_card.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/stat_card.dart';
import '../../widgets/toast_helper.dart';
import 'seat_selection_screen.dart';

class DashboardTab extends StatefulWidget {
  final AppUser user;
  const DashboardTab({super.key, required this.user});

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  final _svc = FirestoreService();
  String _selectedRoute = PalawanRoutes.ppcToBataraza;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BusModel>>(
      stream: _svc.streamBuses(),
      builder: (context, busSnap) {
        if (busSnap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        return StreamBuilder<List<ReservationModel>>(
          stream: _svc.streamReservations(),
          builder: (context, resSnap) {
            final allBuses = busSnap.data ?? [];

            // Get all active bookings for this user
            final myBookings = (resSnap.data ?? [])
                .where((r) =>
            r.passengerUid == widget.user.uid && !r.cancelled)
                .toList();

            final totalSeats =
            allBuses.fold<int>(0, (s, b) => s + b.available);

            final visibleBuses = allBuses
                .where((b) =>
            b.routeName == _selectedRoute &&
                b.driverUsername.isNotEmpty)
                .toList();

            return RefreshIndicator(
              onRefresh: () async => setState(() {}),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                children: [
                  // ==========================================================
                  // 1. WHAT THIS SCREEN IS FOR  (Nielsen #2: match between the
                  //    system and the real world - a question, not a label)
                  // ==========================================================
                  Text(
                    'Where are you going today?',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textPrimary,
                      letterSpacing: -0.2,
                    ),
                  ),
                  const SizedBox(height: 2),
                  const Text(
                    'Live buses and free seats on the Palawan highway',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 18),

                  // ==========================================================
                  // 2. THE ONE CHOICE THAT CHANGES EVERYTHING
                  //    (Nielsen #6: the route is recognised, not recalled - the
                  //    selector sits above the results it controls)
                  // ==========================================================
                  const _SectionLabel('ROUTE DIRECTION'),
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 4),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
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
                                          size: 18,
                                          color: AppColors.primary),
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
                  const SizedBox(height: 18),

                  // ==========================================================
                  // 3. RESULTS - the primary content, with the live count in
                  //    the heading (Nielsen #1: visibility of system status)
                  // ==========================================================
                  Row(
                    children: [
                      const Icon(Icons.directions_bus,
                          size: 18, color: AppColors.primary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Available buses',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppColors.textPrimary,
                          ),
                        ),
                      ),
                      _CountPill(
                        label: visibleBuses.isEmpty
                            ? 'None now'
                            : '${visibleBuses.length} now',
                        color: visibleBuses.isEmpty
                            ? AppColors.textMuted
                            : AppColors.success,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$_selectedRoute · ${totalSeats} seat'
                    '${totalSeats == 1 ? '' : 's'} free in total',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 12),

                  if (visibleBuses.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 28),
                      child: EmptyState(
                        icon: Icons.directions_bus_outlined,
                        title: 'No buses available',
                        message:
                            'No buses are currently assigned to this route. '
                            'Try another direction above.',
                      ),
                    )
                  else
                    ...visibleBuses.map((b) {
                      // Check if the user already has a ticket on this bus
                      final hasBooking =
                          myBookings.any((r) => r.busId == b.id);

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: BusCard(
                          bus: b,
                          hasExistingBooking: hasBooking,
                          onBook: () => _openBookingSheet(b),
                        ),
                      );
                    }),

                  const SizedBox(height: 20),

                  // ==========================================================
                  // 4. SECONDARY - totals, deliberately quiet and below the
                  //    content (Nielsen #8: aesthetic and minimalist design;
                  //    the user's task comes first, the numbers second)
                  // ==========================================================
                  const _SectionLabel('AT A GLANCE'),
                  const SizedBox(height: 8),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: StatCard(
                            icon: Icons.directions_bus,
                            value: '${allBuses.length}',
                            label: 'Buses',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: StatCard(
                            icon: Icons.event_seat,
                            value: '$totalSeats',
                            label: 'Seats',
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: StatCard(
                            icon: Icons.confirmation_num,
                            value: '${myBookings.length}',
                            label: 'My Tickets',
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Icon(Icons.refresh,
                          size: 13, color: AppColors.textMuted),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'Pull down to refresh the live list',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _openBookingSheet(BusModel bus) async {
    int seatCount = 1;
    String? fromBarangay;
    String? toBarangay;
    String type = 'regular';
    bool submitting = false;

    final routeBarangays = PalawanRoutes.orderedBarangays(_selectedRoute);

    double? fareOf() {
      if (fromBarangay == null || toBarangay == null) return null;
      return FareService.roadFareBetweenBarangays(
        from: fromBarangay!,
        to: toBarangay!,
        seats: seatCount,
        passengerType: type,
      );
    }

    double? distanceOf() {
      if (fromBarangay == null || toBarangay == null) return null;
      return FareService.distanceBetweenBarangays(
          fromBarangay!, toBarangay!);
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(builder: (ctx, setSheetState) {
          final fare = fareOf();
          final dist = distanceOf();
          final isDiscounted = FareService.isDiscounted(type);

          return Container(
            decoration: const BoxDecoration(
              color: AppColors.surface,
              borderRadius:
              BorderRadius.vertical(top: Radius.circular(28)),
            ),
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Book Your Seat',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${bus.plate} · $_selectedRoute',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  if (bus.departureTime != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: AppColors.skyBlue.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: AppColors.primary.withValues(alpha: 0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.schedule,
                              size: 18, color: AppColors.primary),
                          const SizedBox(width: 8),
                          Text(
                            'Departure: ${bus.departureLabel}',
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: AppColors.primaryDeep,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],

                  const Text('Seats',
                      style: TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            onPressed: seatCount > 1
                                ? () => setSheetState(() => seatCount--)
                                : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          Text(
                            '$seatCount',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          IconButton(
                            onPressed: seatCount < bus.available
                                ? () => setSheetState(() => seatCount++)
                                : null,
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                      Text(
                        'Max ${bus.available}',
                        style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  const Text('From',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: fromBarangay,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      hintText: 'Select origin barangay',
                      prefixIcon: Icon(Icons.flight_takeoff),
                    ),
                    items: routeBarangays
                        .map((b) => DropdownMenuItem(
                      value: b,
                      child: Text(b,
                          overflow: TextOverflow.ellipsis),
                    ))
                        .toList(),
                    onChanged: (v) =>
                        setSheetState(() => fromBarangay = v),
                  ),
                  const SizedBox(height: 12),

                  const Text('To',
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary)),
                  const SizedBox(height: 6),
                  DropdownButtonFormField<String>(
                    initialValue: toBarangay,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      hintText: 'Select destination barangay',
                      prefixIcon: Icon(Icons.flight_land),
                    ),
                    items: routeBarangays
                        .map((b) => DropdownMenuItem(
                      value: b,
                      child: Text(b,
                          overflow: TextOverflow.ellipsis),
                    ))
                        .toList(),
                    onChanged: (v) =>
                        setSheetState(() => toBarangay = v),
                  ),
                  const SizedBox(height: 12),

                  DropdownButtonFormField<String>(
                    initialValue: type,
                    // ROUND-6 FIX: without isExpanded the selected item
                    // ("Student (20% OFF)") demanded its full intrinsic width and
                    // pushed this row 35 px past the sheet edge.
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Passenger Type',
                      prefixIcon: Icon(Icons.badge_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(
                          value: 'regular', child: Text('Regular')),
                      DropdownMenuItem(
                          value: 'student',
                          child: Text('Student (20% OFF)')),
                      DropdownMenuItem(
                          value: 'pwd', child: Text('PWD (20% OFF)')),
                      DropdownMenuItem(
                          value: 'senior',
                          child: Text('Senior (20% OFF)')),
                    ],
                    onChanged: (v) =>
                        setSheetState(() => type = v ?? 'regular'),
                  ),

                  if (isDiscounted)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color:
                          AppColors.warning.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: AppColors.warning
                                  .withValues(alpha: 0.35)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.badge,
                                size: 16, color: AppColors.warning),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'If you have this kind of ID, please show it to the conductor for discount.',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.warning,
                                  fontWeight: FontWeight.w600,
                                  height: 1.4,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                  const SizedBox(height: 16),

                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.skyBlue.withValues(alpha: 0.6),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.3)),
                    ),
                    child: Column(
                      children: [
                        const Text(
                          'Total Fare',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            letterSpacing: 0.5,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          fare == null
                              ? '—'
                              : '₱${fare.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w800,
                            color: AppColors.primaryDeep,
                          ),
                        ),
                        if (dist != null) ...[
                          const SizedBox(height: 4),
                          Text(
                            // dist is already the ROAD distance (FareService
                            // returns real highway km), so it must NOT be
                            // multiplied by the old winding factor - that
                            // overstated every trip by 20%.
                            '≈ ${dist.toStringAsFixed(1)} km · '
                                '₱${FareService.ratePerKm.toStringAsFixed(2)}/km',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                        if (bus.terminalFee > 0) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Terminal Fee: ₱${bus.terminalFee.toStringAsFixed(0)}',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),

                  const SizedBox(height: 16),

                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: (submitting || fare == null)
                          ? null
                          : () async {
                        if (fromBarangay == null ||
                            toBarangay == null) {
                          ToastHelper.show(
                            context,
                            'Please select both From and To barangays',
                            type: ToastType.error,
                          );
                          return;
                        }
                        if (fromBarangay == toBarangay) {
                          ToastHelper.show(
                            context,
                            'From and To cannot be the same',
                            type: ToastType.error,
                          );
                          return;
                        }

                        final selectedSeats =
                        await Navigator.push<List<String>>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => SeatSelectionScreen(
                              bus: bus,
                              passengerUid: widget.user.uid,
                              desiredSeats: seatCount,
                            ),
                          ),
                        );

                        if (selectedSeats == null ||
                            selectedSeats.isEmpty) {
                          return;
                        }
                        if (selectedSeats.length != seatCount) {
                          if (!ctx.mounted) return;
                          ToastHelper.show(
                            ctx,
                            'Please select exactly $seatCount seat(s)',
                            type: ToastType.error,
                          );
                          return;
                        }

                        setSheetState(() => submitting = true);

                        final reservation = ReservationModel(
                          id: const Uuid().v4(),
                          busId: bus.id,
                          busPlate: bus.plate,
                          busRoute: bus.route,
                          passengerUid: widget.user.uid,
                          passengerName: widget.user.displayName,
                          seats: seatCount,
                          seatNumbers: selectedSeats,
                          fromBarangay: fromBarangay!,
                          toBarangay: toBarangay!,
                          passengerType: type,
                          fare: fare,
                          distanceKm: dist ?? 0.0,
                          timestamp: DateTime.now(),
                          departureTime: bus.departureTime,
                        );

                        final ok = await _svc
                            .createReservation(reservation);

                        if (!ctx.mounted) return;

                        if (!ok) {
                          setSheetState(
                                  () => submitting = false);
                          ToastHelper.show(
                            ctx,
                            'One of the seats was just taken. Please pick again.',
                            type: ToastType.error,
                          );
                          return;
                        }

                        if (ctx.mounted) Navigator.pop(ctx);

                        if (!mounted) return;
                        await _showBookingConfirmation(reservation);
                      },
                      icon: submitting
                          ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2.5,
                        ),
                      )
                          : const Icon(Icons.event_seat, size: 20),
                      label: Text(
                        submitting
                            ? 'Booking...'
                            : 'Proceed to Seat Selection',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
        });
      },
    );
  }

  Future<void> _showBookingConfirmation(ReservationModel r) async {
    final typeLabel = FareService.typeLabel(r.passengerType);

    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => Dialog(
        backgroundColor: AppColors.surface,
        shape:
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        insetPadding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                      horizontal: 24, vertical: 24),
                  decoration: const BoxDecoration(
                    gradient: AppGradients.success,
                    borderRadius:
                    BorderRadius.vertical(top: Radius.circular(24)),
                  ),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.check_circle,
                          size: 40,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Booking Confirmed!',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Reference: #${r.id.substring(0, 8).toUpperCase()}',
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12,
                          letterSpacing: 0.5,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _row(Icons.directions_bus, 'Bus', r.busPlate),
                      const SizedBox(height: 12),
                      _row(Icons.route, 'Route', r.busRoute),
                      const SizedBox(height: 12),
                      _row(
                        Icons.confirmation_num,
                        'Seat${r.seatNumbers.length > 1 ? 's' : ''}',
                        r.seatNumbers.isEmpty
                            ? '—'
                            : '#${r.seatNumbers.join(', #')}',
                      ),
                      const SizedBox(height: 12),
                      _row(Icons.flight_takeoff, 'From', r.fromBarangay),
                      const SizedBox(height: 12),
                      _row(Icons.flight_land, 'To', r.toBarangay),
                      const SizedBox(height: 12),
                      _row(
                          Icons.straighten,
                          'Distance',
                          '${r.distanceKm.toStringAsFixed(1)} km'),
                      const SizedBox(height: 12),
                      _row(Icons.badge_outlined, 'Type', typeLabel),
                      const SizedBox(height: 12),
                      _row(Icons.payments_outlined, 'Fare',
                          '₱${r.fare.toStringAsFixed(2)}'),
                      if (r.departureTime != null) ...[
                        const SizedBox(height: 12),
                        _row(Icons.schedule, 'Departure',
                            _formatTime(r.departureTime!)),
                      ],
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.warning.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.info_outline,
                                size: 16, color: AppColors.warning),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Show this reference when boarding. Bookings are also available in "My Tickets".',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.warning,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.primary,
                            side: const BorderSide(
                                color: AppColors.primary, width: 1.4),
                            padding:
                            const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: const Text('Close'),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(IconData icon, String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 16, color: AppColors.textSecondary),
        const SizedBox(width: 10),
        SizedBox(
          width: 80,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  String _formatTime(DateTime dt) {
    final months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];
    final m = months[dt.month - 1];
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    return '$m ${dt.day}, ${dt.year} · $h:$min $ampm';
  }
}

/// The small uppercase heading that groups a block of the dashboard.
class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        letterSpacing: 1.1,
        color: AppColors.textMuted,
      ),
    );
  }
}

/// Status pill used next to a section heading ("3 now", "None now").
class _CountPill extends StatelessWidget {
  const _CountPill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: color,
        ),
      ),
    );
  }
}
