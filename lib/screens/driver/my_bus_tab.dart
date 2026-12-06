import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/bus_model.dart';
import '../../models/bus_type.dart';
import '../../models/user_model.dart';
import '../../services/firestore_service.dart';
import '../../services/location_service.dart';
import '../../services/trip_broadcast.dart';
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

  /// ROUND-17: the trip itself lives in TripBroadcast, NOT in this widget.
  /// dispose() used to call _loc.stopTrip(), and because driver_home builds its
  /// body as `tabs[_index]`, opening Bookings or Live Map disposed this tab and
  /// silently killed the GPS broadcast - the bus then froze until "Go Live" was
  /// pressed again. Nothing here stops the trip any more: only "Go Offline",
  /// sign-out, or losing the bus assignment does.
  Timer? _ticker;
  String? _resumedFor;

  @override
  void initState() {
    super.initState();
    // Keeps the "GPS 3 s ago" text honest while the tab is open.
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted && TripBroadcast.isLive) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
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

    final granted = await _loc.ensurePermission();
    if (!granted) {
      if (mounted) {
        ToastHelper.show(context,
            'Location permission is required to start a trip.',
            type: ToastType.error);
      }
      return;
    }

    final bus = _currentBus!;

    // ROUND-17: ONE call owns the whole trip from here on - first position,
    // `tripActive: true`, then a write every 100 m / 15 s for as long as the
    // trip is live, even while the crew is on another tab.
    await TripBroadcast.start(bus: bus, service: _svc);
    _resumedFor = bus.id;

    if (mounted) {
      setState(() {});
      final st = TripBroadcast.status.value;
      if (st.lastPublishAt == null) {
        ToastHelper.show(
            context,
            'Trip started · waiting for a GPS fix. Move near an open area.',
            type: ToastType.warning);
      } else {
        ToastHelper.show(context,
            'You are live · passengers can see this bus now',
            type: ToastType.success);
      }
    }
  }

  Future<void> _stopTrip() async {
    if (_currentBus != null && !_ownsCurrentBus()) return;
    final confirm = await showConfirmDialog(
      context,
      title: 'Go offline?',
      message:
      'The bus will stop broadcasting location. Passengers will no longer see '
          'its live position.',
      confirmLabel: 'Go Offline',
      confirmColor: AppColors.danger,
      icon: Icons.stop_circle,
    );
    if (!confirm) return;

    // Stop the app-wide broadcast BEFORE clearing the flag, so the auto-resume
    // below cannot switch it straight back on while Firebase catches up.
    TripBroadcast.stop();
    _loc.stopTrip();
    _resumedFor = null;
    if (_currentBus != null) {
      await _svc.updateBus(_currentBus!.copyWith(tripActive: false));
    }
    if (mounted) {
      setState(() {});
      ToastHelper.show(context, 'You are offline - passengers can no longer see this bus',
          type: ToastType.warning);
    }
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

        // ROUND-17: if this bus is still flagged live (app restarted, tab
        // rebuilt, crew came back from another screen), re-attach instead of
        // silently not broadcasting.
        if (bus.tripActive &&
            _ownsCurrentBus() &&
            !TripBroadcast.isLive &&
            TripBroadcast.mayAutoResume &&
            _resumedFor != bus.id) {
          _resumedFor = bus.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            TripBroadcast.start(bus: bus, service: _svc).catchError((Object e) {
              debugPrint('Auto-resume failed: $e');
            });
          });
        }

        final tracking = TripBroadcast.isLive || _loc.isTracking || bus.tripActive;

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
                  if (tracking) ...[
                    const SizedBox(height: 12),
                    const _LiveStrip(),
                  ],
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
                  // ROUND-15: the words the crew actually use. One tap = live.
                  tracking ? 'Go Offline' : 'Go Live',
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
                  'Following the bus: a new position every 100 m or 15 s, '
                  'even on other tabs',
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
/// ROUND-17: the crew can SEE that the phone is publishing, instead of guessing
/// whether "Go Live" worked. Shows the write count, GPS freshness and metres
/// since the last write.
class _LiveStrip extends StatelessWidget {
  const _LiveStrip();

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TripStatus>(
      valueListenable: TripBroadcast.status,
      builder: (context, st, _) {
        final fixAt = st.lastFixAt;
        final age = fixAt == null ? null : DateTime.now().difference(fixAt);
        final metres = st.metres.round();
        final parts = <String>[
          '${st.publishes} update${st.publishes == 1 ? '' : 's'} sent',
          '$metres m since last',
          if (age != null) 'GPS ${age.inSeconds}s ago',
          if (!st.wakeLock || LocationService.wakeLockRefused.value)
            'wake lock off',
        ];
        final bad = st.error != null;
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.16),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(
                bad ? Icons.error_outline : Icons.sensors,
                size: 14,
                color: Colors.white,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  bad ? 'GPS error: ${st.error}' : parts.join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
