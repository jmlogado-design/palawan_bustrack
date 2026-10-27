import 'package:flutter/material.dart';

import '../../models/bus_model.dart';
import '../../models/bus_type.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/location_service.dart';
import '../../utils/constants.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/seat_badge.dart';
import '../../widgets/toast_helper.dart';

class MyBusTab extends StatefulWidget {
  final AppUser user;

  /// Injected for tests; production passes nothing and FirestoreService() is used.
  final FirestoreService? service;

  const MyBusTab({super.key, required this.user, this.service});

  @override
  State<MyBusTab> createState() => _MyBusTabState();
}

class _MyBusTabState extends State<MyBusTab> {
  late final FirestoreService _svc = widget.service ?? FirestoreService();
  final _loc = LocationService();

  /// Created ONCE. Calling `_svc.streamBuses()` inside build() made a brand new
  /// Firestore listener every frame, which is what pinned the CPU and span the
  /// "Hosting view in view hierarchy for platform view: 0..53" log.
  late final Stream<List<BusModel>> _busStream = _svc.streamBuses();
  BusModel? _currentBus;
  int _updateCount = 0;

  @override
  void dispose() {
    _loc.stopTrip();
    super.dispose();
  }

  Future<TimeOfDay?> _pickTime({TimeOfDay? initial}) async {
    return showTimePicker(
      context: context,
      initialTime: initial ?? TimeOfDay.now(),
      helpText: 'SELECT DEPARTURE TIME',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          timePickerTheme: const TimePickerThemeData(
            backgroundColor: AppColors.surface,
            hourMinuteColor: AppColors.surfaceLight,
            hourMinuteTextColor: AppColors.textPrimary,
            dialBackgroundColor: AppColors.surfaceLight,
            dialHandColor: AppColors.primary,
            dialTextColor: AppColors.textPrimary,
            entryModeIconColor: AppColors.primary,
            helpTextStyle: TextStyle(
                color: AppColors.textSecondary,
                fontSize: 12,
                fontWeight: FontWeight.w600),
          ),
          textButtonTheme: TextButtonThemeData(
            style: TextButton.styleFrom(foregroundColor: AppColors.primary),
          ),
        ),
        child: child!,
      ),
    );
  }

  DateTime _combineNowWithTime(TimeOfDay time) {
    final now = DateTime.now();
    return DateTime(now.year, now.month, now.day, time.hour, time.minute);
  }

  /// Refuses to write to a bus that is not this account's.
  bool _ownsCurrentBus() {
    final bus = _currentBus;
    if (bus == null) return false;
    if (bus.isDrivenBy(uid: widget.user.uid, username: widget.user.username)) {
      return true;
    }
    debugPrint('Blocked write: bus ${bus.id} is not assigned to '
        '${widget.user.username} (${widget.user.uid})');
    return false;
  }

  Future<void> _startTrip() async {
    if (_currentBus == null) return;
    if (!_ownsCurrentBus()) {
      if (mounted) {
        ToastHelper.show(context,
            'This bus is assigned to another driver account.',
            type: ToastType.error);
      }
      return;
    }

    final pickedTime = await _pickTime(
      initial: _currentBus!.departureTime != null
          ? TimeOfDay.fromDateTime(_currentBus!.departureTime!)
          : null,
    );
    if (pickedTime == null) return;

    final departure = _combineNowWithTime(pickedTime);

    final granted = await _loc.ensurePermission();
    if (!granted) {
      if (mounted) {
        ToastHelper.show(context,
            'Location permission is required to start a trip.',
            type: ToastType.error);
      }
      return;
    }

    final busId = _currentBus!.id;

    // ---- Publish the REAL position FIRST -------------------------------------
    // Before this fix the app only wrote `tripActive: true` here and waited for
    // the 15-second location stream to produce its first event. Until that
    // event arrived the bus document had no lat/lon at all, so the map fell
    // back to its Puerto Princesa default - that is why every driver looked
    // parked in PPC. Now we ask for one position up front and store it.
    final fix = await _loc.getCurrentPosition();

    if (fix != null) {
      await _svc.updateBusLocation(
        busId,
        fix.latitude,
        fix.longitude,
        heading: fix.heading,
        speed: fix.speed * 3.6,
      );
    }

    await _svc.updateBus(_currentBus!.copyWith(
      tripActive: true,
      departureTime: departure,
      lastUpdated: DateTime.now(),
      // Only attach coordinates when we actually have them; copyWith marks the
      // model as having a fix at the same time.
      lat: fix?.latitude,
      lon: fix?.longitude,
    ));

    // Stream keeps the position fresh from here on. `pushImmediately: false`
    // because we just published a position above.
    _loc.startTrip(
      pushImmediately: false,
      onUpdate: (pos) async {
        await _svc.updateBusLocation(
          busId,
          pos.latitude,
          pos.longitude,
          heading: pos.heading,
          speed: pos.speed * 3.6,
        );
        if (mounted) setState(() => _updateCount++);
      },
      onError: (e) => debugPrint('Location error: $e'),
    );

    if (mounted) {
      setState(() {});
      if (fix == null) {
        // Honest message instead of a silent placeholder pin.
        ToastHelper.show(
            context,
            'Trip started · waiting for GPS fix. Move near an open area.',
            type: ToastType.warning);
      } else {
        ToastHelper.show(
            context, 'Trip started · Departure at ${_formatTime(departure)}',
            type: ToastType.success);
      }
    }
  }

  Future<void> _stopTrip() async {
    if (_currentBus != null && !_ownsCurrentBus()) return;
    final confirm = await showConfirmDialog(
      context,
      title: 'End trip?',
      message:
      'The bus will stop broadcasting location. Passengers will no longer see live position.',
      confirmLabel: 'End Trip',
      confirmColor: AppColors.danger,
      icon: Icons.stop_circle,
    );
    if (!confirm) return;

    _loc.stopTrip();
    if (_currentBus != null) {
      await _svc.updateBus(_currentBus!.copyWith(tripActive: false));
    }
    if (mounted) {
      setState(() => _updateCount = 0);
      ToastHelper.show(context, 'Trip ended', type: ToastType.warning);
    }
  }

  Future<void> _editDepartureTime() async {
    if (_currentBus != null && !_ownsCurrentBus()) return;
    if (_currentBus == null) return;
    final picked = await _pickTime(
      initial: _currentBus!.departureTime != null
          ? TimeOfDay.fromDateTime(_currentBus!.departureTime!)
          : null,
    );
    if (picked == null) return;
    final newTime = _combineNowWithTime(picked);
    await _svc.updateBus(_currentBus!.copyWith(departureTime: newTime));
    if (mounted) {
      setState(() {});
      ToastHelper.show(context,
          'Departure time updated: ${_formatTime(newTime)}',
          type: ToastType.success);
    }
  }

  String _formatTime(DateTime dt) {
    final h = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final ampm = dt.hour >= 12 ? 'PM' : 'AM';
    final min = dt.minute.toString().padLeft(2, '0');
    return '$h:$min $ampm';
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<BusModel>>(
      stream: _busStream,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        final buses = snap.data ?? [];
        // Match by Firebase uid first, then by username. One phone, six driver
        // accounts: without the uid check a bus could be picked by a name other
        // accounts also match, and one account's GPS then moved another bus.
        final myBus = buses
            .where((b) => b.isDrivenBy(
                uid: widget.user.uid, username: widget.user.username))
            .toList();

        if (myBus.isEmpty) {
          return const EmptyState(
            icon: Icons.directions_bus_outlined,
            title: 'No Bus Assigned',
            message: 'Please contact the administrator to assign you a bus.',
          );
        }

        _currentBus = myBus.first;
        final bus = _currentBus!;
        final tracking = _loc.isTracking || bus.tripActive;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            // ---------- Header ----------
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: AppGradients.primary,
                borderRadius: BorderRadius.circular(24),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.25),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          bus.plate,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 26,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: tracking
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.24),
                          borderRadius: BorderRadius.circular(30),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: tracking
                                    ? AppColors.success
                                    : Colors.white,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              tracking ? 'LIVE' : 'OFFLINE',
                              style: TextStyle(
                                color: tracking
                                    ? AppColors.success
                                    : Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(bus.route,
                      style: const TextStyle(color: Colors.white70)),
                  const SizedBox(height: 10),
                  Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      bus.busType.shortBadge,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  // Wrapping instead of a fixed Row: three pills with long
                  // text ("Bataraza Terminal") used to overflow the card by a
                  // few pixels on a 360 dp phone. Now they flow onto a second
                  // line instead of drawing the yellow/black overflow stripes.
                  Wrap(
                    alignment: WrapAlignment.spaceAround,
                    spacing: 12,
                    runSpacing: 10,
                    children: [
                      _pill('${bus.available}', 'Available'),
                      _pill('${bus.capacity}', 'Capacity'),
                      _pill(bus.nextStop, 'Next Stop'),
                    ],
                  ),
                  if (tracking && _updateCount > 0) ...[
                    const SizedBox(height: 12),
                    Text(
                      '$_updateCount updates sent',
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ---------- Departure time card ----------
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.primary.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.schedule,
                        color: AppColors.primary, size: 22),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Departure Time',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          bus.departureTime != null
                              ? _formatTime(bus.departureTime!)
                              : 'Not set',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: bus.departureTime != null
                                ? AppColors.textPrimary
                                : AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _editDepartureTime,
                    icon: const Icon(Icons.edit, size: 16),
                    label: Text(
                        bus.departureTime != null ? 'Change' : 'Set'),
                    style:
                    TextButton.styleFrom(foregroundColor: AppColors.primary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // ---------- Seat status ----------
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.event_seat,
                      color: AppColors.primary, size: 20),
                  const SizedBox(width: 10),
                  // Flexible: "Seat Status" must give way to the badge instead
                  // of overflowing (4.5 px at 360 dp, 130 px with a large font).
                  const Flexible(
                    child: Text(
                      'Seat Status',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 8),
                  SeatBadge(bus: bus),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // ---------- Trip control ----------
            const Text('Trip Control',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: tracking ? _stopTrip : _startTrip,
                icon: Icon(tracking ? Icons.stop_circle : Icons.play_circle,
                    size: 22),
                label: Text(
                  tracking ? 'Stop Trip' : 'Start Trip',
                  style: const TextStyle(
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor:
                  tracking ? AppColors.danger : AppColors.success,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16)),
                  elevation: 4,
                ),
              ),
            ),
            if (tracking)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Broadcasting GPS location every 15 seconds',
                  style: TextStyle(
                    color: AppColors.textSecondary,
                    fontSize: 12,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
            const SizedBox(height: 24),

            // ---------- Bus status actions ----------
            const Text('Bus Status Actions',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            _actionButton(
              label: 'Mark as Full',
              color: AppColors.danger,
              icon: Icons.block,
              onTap: () async {
                final confirmed = await showConfirmDialog(
                  context,
                  title: 'Mark bus as FULL?',
                  message:
                  'New passengers will no longer be able to book ${bus.plate}. You can reset this later.',
                  confirmLabel: 'Mark Full',
                  confirmColor: AppColors.danger,
                  icon: Icons.block,
                );
                if (!confirmed) return;
                await _svc.updateBus(bus.copyWith(available: 0, full: true));
                if (context.mounted) {
                  ToastHelper.show(context, 'Bus marked as FULL',
                      type: ToastType.warning);
                }
              },
            ),
            _actionButton(
              label: 'Reset Seat Availability',
              color: AppColors.success,
              icon: Icons.refresh,
              onTap: () async {
                final confirmed = await showConfirmDialog(
                  context,
                  title: 'Reset all seats?',
                  message:
                  'This will clear every seat on ${bus.plate} back to free. Only do this when the bus is empty.',
                  confirmLabel: 'Reset All Seats',
                  confirmColor: AppColors.success,
                  icon: Icons.refresh,
                );
                if (!confirmed) return;

                await _svc.resetBusSeats(bus.id);

                if (context.mounted) {
                  ToastHelper.show(
                      context,
                      'All seats reset to ${bus.capacity}',
                      type: ToastType.success);
                }
              },
            ),
            _actionButton(
              label: 'Send Arrival Alert',
              color: AppColors.warning,
              icon: Icons.notifications,
              onTap: () => _sendAlert(bus),
            ),
          ],
        );
      },
    );
  }

  Widget _pill(String value, String label) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      // Long values ("Bataraza Terminal") shrink to fit instead of pushing the
      // row wider than the card.
      Text(
        value,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        softWrap: false,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w800,
        ),
      ),
      Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white70, fontSize: 11),
      ),
    ],
  );

  Widget _actionButton({
    required String label,
    required Color color,
    required IconData icon,
    required VoidCallback onTap,
  }) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: onTap,
            icon: Icon(icon, size: 18),
            label: Text(label),
            style: ElevatedButton.styleFrom(
              backgroundColor: color,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
          ),
        ),
      );

  Future<void> _sendAlert(BusModel bus) async {
    final ctrl = TextEditingController(text: bus.nextStop);
    final newStop = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Send Arrival Alert',
            style: TextStyle(fontWeight: FontWeight.w800)),
        content: TextField(
          controller: ctrl,
          decoration: const InputDecoration(
            labelText: 'Next stop',
            prefixIcon: Icon(Icons.place_outlined),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.warning,
              foregroundColor: Colors.white,
            ),
            child: const Text('Send'),
          ),
        ],
      ),
    );
    if (newStop != null && newStop.isNotEmpty) {
      await _svc.updateBus(bus.copyWith(nextStop: newStop));
      if (mounted) {
        ToastHelper.show(context, 'Alert sent: $newStop',
            type: ToastType.success);
      }
    }
  }
}