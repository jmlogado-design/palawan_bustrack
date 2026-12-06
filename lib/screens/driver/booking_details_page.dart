import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../models/bus_model.dart';
import '../../models/reservation_model.dart';
import '../../services/firestore_service.dart';
import '../../utils/constants.dart';
import '../../widgets/confirm_dialog.dart';
import '../../widgets/toast_helper.dart';

/// Full-screen booking details for the bus personnel.
///
/// ROUND-18 - why a PAGE and not a bottom sheet:
/// the crew reported "the info shows and then it closes by itself" even after
/// the sheet was introduced. A modal bottom sheet is still a *dismissible*
/// surface: a drag or a gesture that is already travelling when the card is
/// tapped (the list is nearly always scrolling) flicks it away, and on some
/// phones the sheet is dismissed in the same gesture that opened it. A pushed
/// route cannot be dragged, swiped or flicked away - it only closes with the X /
/// back arrow - which is exactly what the crew asked for.
///
/// It also keeps its own copy of the booking, so a reservation stream that
/// re-emits (or drops the row) cannot blank the page. If the booking is really
/// gone (refused on another crew phone), the page says so instead of vanishing.
class BookingDetailsPage extends StatefulWidget {
  const BookingDetailsPage({
    super.key,
    required this.bus,
    required this.reservation,
    required this.service,
    this.trackStream,
  });

  final BusModel bus;

  /// The booking as the crew tapped it. Never rebuilt away.
  final ReservationModel reservation;
  final FirestoreService service;

  /// Optional: the reservations stream, so the page can notice that the booking
  /// was accepted/declined somewhere else while the crew was reading it.
  final Stream<List<ReservationModel>>? trackStream;

  @override
  State<BookingDetailsPage> createState() => _BookingDetailsPageState();
}

class _BookingDetailsPageState extends State<BookingDetailsPage> {
  late ReservationModel _booking = widget.reservation;
  bool _busy = false;

  /// True when the booking no longer exists in the live list.
  bool _removedElsewhere = false;

  @override
  void initState() {
    super.initState();
    final stream = widget.trackStream;
    if (stream == null) return;
    _sub = stream.listen((list) {
      if (!mounted) return;
      final match = list.where((r) => r.id == _booking.id);
      if (match.isEmpty) {
        setState(() => _removedElsewhere = true);
        return;
      }
      final fresh = match.first;
      if (fresh.driverAccepted != _booking.driverAccepted ||
          fresh.cancelled != _booking.cancelled) {
        setState(() => _booking = fresh);
      }
    });
  }

  StreamSubscription<List<ReservationModel>>? _sub;

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  String get _seatLabel => _booking.seatNumbers.isNotEmpty
      ? 'Seat${_booking.seatNumbers.length > 1 ? "s" : ""} '
          '#${_booking.seatNumbers.join(", #")}'
      : '${_booking.seats} seat(s)';

  Future<void> _accept() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.service.acceptReservation(_booking.id);
      if (!mounted) return;
      ToastHelper.show(context, 'Booking accepted', type: ToastType.success);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ToastHelper.show(context, 'Could not accept: $e', type: ToastType.error);
    }
  }

  Future<void> _decline() async {
    if (_busy) return;
    final ok = await showConfirmDialog(
      context,
      title: 'Decline this booking?',
      message: 'Decline ${_booking.passengerName}\'s reservation? The seats '
          '($_seatLabel) will be released back to the bus.',
      confirmLabel: 'Decline',
      confirmColor: AppColors.danger,
      icon: Icons.cancel_outlined,
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.service.declineBookingWithSeatRelease(
        reservationId: _booking.id,
        busId: _booking.busId,
        seatNumbers: _booking.seatNumbers,
        busCapacity: widget.bus.capacity,
      );
      if (!mounted) return;
      ToastHelper.show(context, 'Booking declined - seats freed',
          type: ToastType.warning);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _busy = false);
      ToastHelper.show(context, 'Could not decline: $e',
          type: ToastType.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final accepted = _booking.driverAccepted;
    final statusColor = accepted ? AppColors.success : AppColors.warning;

    return Scaffold(
      backgroundColor: AppColors.bgLight,
      appBar: AppBar(
        title: const Text('Booking'),
        actions: [
          IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _booking.passengerName,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    _statusChip(statusColor),
                  ],
                ),
                const SizedBox(height: 14),
                _detailRow(Icons.confirmation_num_outlined, 'Seats', _seatLabel),
                _detailRow(Icons.arrow_forward, 'Route',
                    '${_booking.fromBarangay} - ${_booking.toBarangay}'),
                _detailRow(Icons.payments_outlined, 'Fare',
                    'P${_booking.fare.toStringAsFixed(2)}'),
                _detailRow(
                  Icons.badge_outlined,
                  'Passenger type',
                  _booking.passengerType.isEmpty
                      ? 'Regular'
                      : _booking.passengerType[0].toUpperCase() +
                          _booking.passengerType.substring(1),
                ),
                _detailRow(Icons.access_time, 'Booked',
                    DateFormat.yMMMd().add_jm().format(_booking.timestamp)),
                _detailRow(Icons.directions_bus, 'Bus', widget.bus.plate),
                const SizedBox(height: 6),
                Text(
                  _removedElsewhere
                      ? 'This booking is no longer in the live list - it was '
                          'probably accepted or cancelled on another phone.'
                      : 'This booking stays on screen until you close it.',
                  style: TextStyle(
                    fontSize: 11,
                    color: _removedElsewhere
                        ? AppColors.danger
                        : AppColors.textMuted,
                    fontWeight:
                        _removedElsewhere ? FontWeight.w700 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
          if (_booking.cancelled) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.danger.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                    color: AppColors.danger.withValues(alpha: 0.3)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.info_outline, color: AppColors.danger, size: 18),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'The passenger cancelled this booking.',
                      style: TextStyle(
                          color: AppColors.danger, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 20),
          if (!accepted)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _busy ? null : _decline,
                    icon: const Icon(Icons.cancel_outlined),
                    label: const Text('Decline'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.danger,
                      side: const BorderSide(color: AppColors.danger),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _busy ? null : _accept,
                    icon: const Icon(Icons.check),
                    label: const Text('Accept'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.success,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                    ),
                  ),
                ),
              ],
            )
          else
            Row(
              children: [
                const Icon(Icons.verified, color: AppColors.success, size: 18),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'You already accepted this booking.',
                    style: const TextStyle(
                        color: AppColors.success, fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _statusChip(Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.15),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          _booking.driverAccepted ? 'ACCEPTED' : 'PENDING',
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w800,
            color: color,
          ),
        ),
      );

  Widget _detailRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: AppColors.primary),
          const SizedBox(width: 10),
          SizedBox(
            width: 116,
            child: Text(
              label,
              style: const TextStyle(
                  color: AppColors.textSecondary, fontSize: 13),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
