import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/bus_model.dart';
import '../models/reservation_model.dart';
import '../models/pickup_model.dart';
import '../models/user_model.dart';
import '../models/seat_map.dart';
import '../utils/pbc1_codec.dart';

class FirestoreService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  // ==================== USERS ====================

  Future<AppUser?> getUser(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    return AppUser.fromMap(doc.data()!);
  }

  Stream<List<AppUser>> streamUsers() {
    return _db.collection('users').snapshots().map(
          (s) => s.docs.map((d) => AppUser.fromMap(d.data())).toList(),
    );
  }

  Future<void> createUserProfile(AppUser user) async {
    await _db.collection('users').doc(user.uid).set(user.toMap());
    await _log('New ${user.role.name} registered: ${user.displayName}');
  }

  Future<void> updateUserStrikes(String uid, int strikes) async {
    await _db.collection('users').doc(uid).update({'strikes': strikes});
    await _log('Strikes updated for user $uid â†’ $strikes');
  }

  Future<void> deleteUser(String uid) async {
    await _db.collection('users').doc(uid).delete();
    await _log('User deleted: $uid');
  }

  // ==================== BUSES ====================

  // One shared listener for the whole service instance.
  //
  // WHY THIS MATTERS (device log: "Hosting view in view hierarchy for platform
  // view: 0 ... 53", "Skipped 112 frames", "Lost connection to device"):
  // every call used to open a NEW Firestore listener. Screens call this from
  // build(), so each frame re-subscribed the StreamBuilder, which dropped it
  // back to ConnectionState.waiting and made map screens tear down and rebuild
  // their Android platform view. Now the same stream object is returned every
  // time, so a rebuild no longer touches the subscription at all.
  //
  // A listener that arrives late is given the last known list immediately
  // instead of waiting for the next Firestore push.
  // NOTE: these are STATIC on purpose.
  //
  // Several screens do `final svc = FirestoreService();` inside build(), so
  // they get a brand new service on every frame. With per-instance state each
  // of those opened its own listener and handed the StreamBuilder a different
  // stream object, which re-subscribed it, dropped it to "waiting" and made map
  // screens rebuild their Android platform view again and again. Sharing one
  // hub across every instance means the stream object never changes, so a
  // rebuild costs nothing.
  Stream<List<BusModel>> streamBuses() => _busesStream ??= _makeBusesStream();

  static Stream<List<BusModel>>? _busesStream;
  static StreamController<List<BusModel>>? _busesHub;
  static StreamSubscription<List<BusModel>>? _busesSub;
  static List<BusModel>? _lastBuses;

  /// Drop the shared bus listener and every cached list.
  ///
  /// Called on sign-out: on one phone with several accounts the next account
  /// must not be handed the previous account's snapshot at once, and the old
  /// listener (created with the old auth token) must stop.
  static void resetBusCache() {
    _resetReservationCache();
    _busesSub?.cancel();
    _busesSub = null;
    final hub = _busesHub;
    _busesHub = null;
    _busesStream = null;
    _lastBuses = null;
    if (hub != null && !hub.isClosed) hub.close();
  }

  static Stream<List<BusModel>> _makeBusesStream() {
    final hub = StreamController<List<BusModel>>.broadcast(
      onListen: _startBusesListener,
    );
    _busesHub = hub;

    return Stream<List<BusModel>>.multi((emit) {
      // Replay the latest snapshot so a new screen paints at once.
      final last = _lastBuses;
      if (last != null) emit.add(last);

      final sub = hub.stream.listen(
        emit.add,
        onError: emit.addError,
        onDone: emit.close,
      );
      emit.onCancel = sub.cancel;
    });
  }

  static void _startBusesListener() {
    if (_busesSub != null) return;
    _busesSub = _db
        .collection('buses')
        .orderBy('plate')
        .snapshots()
        .map((s) => s.docs.map((d) => BusModel.fromMap(d.data())).toList())
        .listen(
      (buses) {
        _lastBuses = buses;
        final hub = _busesHub;
        if (hub != null && !hub.isClosed) hub.add(buses);
      },
      onError: (Object error, StackTrace stack) {
        final hub = _busesHub;
        if (hub != null && !hub.isClosed) hub.addError(error, stack);
      },
    );
  }

  /// Listens to a single bus in real-time.
  /// Used by the seat selection screen to prevent double-booking.
  Stream<BusModel> streamSingleBus(String busId) {
    return _db.collection('buses').doc(busId).snapshots().map((doc) {
      if (!doc.exists) throw Exception('Bus not found');
      return BusModel.fromMap(doc.data()!);
    });
  }

  Future<List<BusModel>> getAllBuses() async {
    final snap = await _db.collection('buses').orderBy('plate').get();
    return snap.docs.map((d) => BusModel.fromMap(d.data())).toList();
  }

  Future<void> addBus(BusModel bus) async {
    await _db.collection('buses').doc(bus.id).set(bus.toMap());
    await _log('New bus added: ${bus.plate} (${bus.route})');
  }

  Future<void> updateBus(BusModel bus) async {
    await _db.collection('buses').doc(bus.id).update(bus.toMap());
  }

  Future<void> deleteBus(String busId) async {
    await _db.collection('buses').doc(busId).delete();
    await _log('Bus deleted: $busId');
  }

  Future<void> assignDriver(String busId, String driverUsername) async {
    // Store the driver's uid alongside the name. The name is a label a human
    // types; the uid is the account. Since you run every account on one phone,
    // the uid is what makes each login write to its own bus.
    String driverUid = '';
    final name = driverUsername.trim();
    if (name.isNotEmpty) {
      try {
        final q = await _db
            .collection('users')
            .where('role', isEqualTo: 'driver')
            .where('username', isEqualTo: name)
            .limit(1)
            .get();
        if (q.docs.isNotEmpty) {
          final d = q.docs.first;
          driverUid = (d.data()['uid'] ?? d.id).toString();
        }
      } catch (_) {
        // Lookup failed (offline / rules): fall back to the username only.
      }
    }
    await _db.collection('buses').doc(busId).update({
      'driverUsername': driverUsername,
      'driverUid': driverUid,
    });
    await _log(driverUsername.isEmpty
        ? 'Bus $busId unassigned (no driver)'
        : 'Bus $busId assigned to driver $driverUsername');
  }

  /// Returns all users with role == 'driver', sorted by username.
  Future<List<AppUser>> getAllDrivers() async {
    final snap = await _db
        .collection('users')
        .where('role', isEqualTo: 'driver')
        .get();
    final list = snap.docs.map((d) => AppUser.fromMap(d.data())).toList();
    list.sort((a, b) => a.username.compareTo(b.username));
    return list;
  }

  Future<void> updateBusLocation(
      String busId,
      double lat,
      double lon, {
        double? heading,
        double? speed,
      }) async {
    // Reject nonsense before it reaches Firestore (0,0 = "no fix" from some
    // GPS chips; out-of-range = corrupt data). Writing it would park the bus
    // off the coast of Africa on every map in the app.
    if (lat == 0 && lon == 0) return;
    if (lat.abs() > 90 || lon.abs() > 180) return;
    if (lat.isNaN || lon.isNaN) return;

    // PBC-1 token, written ALONGSIDE the named fields during rollout.
    //
    // Older installations read lat/lon/heading/speed directly and cannot
    // interpret the token, so the named fields must stay until every driver
    // has updated the application. See PBC-1 merge stage 5.
    //
    // A fix the codec refuses (e.g. outside the encodable hemisphere) simply
    // omits the token; the named fields still carry the position.
    String? token;
    try {
      token = Pbc1Codec.encode(Pbc1Fix(
        lat: lat,
        lon: lon,
        heading: heading ?? 0.0,
        speed: speed ?? 0.0,
      ));
    } on FormatException catch (e) {
      debugPrint('PBC-1: token omitted for $busId: $e');
    }

    await _db.collection('buses').doc(busId).update({
      'lat': lat,
      'lon': lon,
      // Marks these coordinates as a REAL fix, so the map stops treating them
      // as the old Puerto Princesa placeholder (see BusModel._detectFix).
      'posSource': 'gps',
      'heading': heading ?? 0.0,
      'speed': speed ?? 0.0,
      'lastUpdated': DateTime.now().toIso8601String(),
      if (token != null) 'p': token,
    });
  }

  Future<void> updateSeatMap(String busId, SeatMap seatMap) async {
    final occupied = seatMap.occupiedCount;
    final ref = _db.collection('buses').doc(busId);
    final snap = await ref.get();
    if (!snap.exists) return;
    final capacity = (snap.data()!['capacity'] ?? 60) as int;

    await ref.update({
      'seatMap': seatMap.toMap(),
      'available': capacity - occupied,
      'full': capacity - occupied <= 0,
    });
  }

  // ==================== RESERVATIONS & ATOMIC BOOKING ====================

  /// Same idea as [streamBuses]: ONE listener for every screen.
  ///
  /// My Tickets, Bookings, Users and Logs all call this from build(). A fresh
  /// listener per call made each rebuild restart the subscription (the screen
  /// flickered back to its spinner and Firestore was queried over and over).
  /// The stream object is now stable and a late screen gets the last list at
  /// once.
  ///
  /// [reservationsSource] exists only for tests/previews; the app leaves it
  /// null and the real Firestore query is used.
  Stream<List<ReservationModel>> streamReservations() =>
      _resStream ??= _makeReservationsStream();

  static Stream<List<ReservationModel>> Function()? reservationsSource;

  static Stream<List<ReservationModel>>? _resStream;
  static StreamController<List<ReservationModel>>? _resHub;
  static StreamSubscription<List<ReservationModel>>? _resSub;
  static List<ReservationModel>? _lastReservations;

  static void _resetReservationCache() {
    _resSub?.cancel();
    _resSub = null;
    final hub = _resHub;
    _resHub = null;
    _resStream = null;
    _lastReservations = null;
    if (hub != null && !hub.isClosed) hub.close();
  }

  static Stream<List<ReservationModel>> _makeReservationsStream() {
    final hub = StreamController<List<ReservationModel>>.broadcast(
      onListen: _startReservationsListener,
    );
    _resHub = hub;

    return Stream<List<ReservationModel>>.multi((emit) {
      final last = _lastReservations;
      if (last != null) emit.add(last);

      final sub = hub.stream.listen(
        emit.add,
        onError: emit.addError,
        onDone: emit.close,
      );
      emit.onCancel = sub.cancel;
    });
  }

  static void _startReservationsListener() {
    if (_resSub != null) return;
    final source = reservationsSource?.call() ??
        _db
            .collection('reservations')
            .orderBy('timestamp', descending: true)
            .snapshots()
            .map((s) => s.docs
                .map((d) => ReservationModel.fromMap(d.data()))
                .toList());
    _resSub ??= source.listen(
      (rows) {
        _lastReservations = rows;
        final hub = _resHub;
        if (hub != null && !hub.isClosed) hub.add(rows);
      },
      onError: (Object error, StackTrace stack) {
        final hub = _resHub;
        if (hub != null && !hub.isClosed) hub.addError(error, stack);
      },
    );
  }

  Stream<List<ReservationModel>> streamReservationsForBus(String busId) {
    return _db
        .collection('reservations')
        .where('busId', isEqualTo: busId)
        .where('cancelled', isEqualTo: false)
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((s) =>
        s.docs.map((d) => ReservationModel.fromMap(d.data())).toList());
  }

  /// ROUND-38 â€” index-free reservations stream for the crew's Bookings tab.
  ///
  /// [streamReservationsForBus] asks Firestore for
  ///     where busId == X  AND  cancelled == false  ORDER BY timestamp DESC
  /// That needs a composite index, and an ORDER BY on a field that a document
  /// does not carry makes Firestore skip that document entirely. Both failures
  /// reach the screen as the same thing: "No bookings yet", with no error.
  ///
  /// This query asks for ONE field - nothing to index, no document to lose -
  /// and the filtering and the ordering happen on the device. It is what the
  /// driver's Bookings tab uses.
  Stream<List<ReservationModel>> streamCrewReservations(String busId) {
    final id = busId.trim();
    if (id.isEmpty) {
      return Stream<List<ReservationModel>>.value(const <ReservationModel>[]);
    }
    return _db
        .collection('reservations')
        .where('busId', isEqualTo: id)
        .snapshots()
        .map((snap) {
      final list = snap.docs.map((d) {
        final data = <String, dynamic>{...d.data()};
        // Older documents were written without the 'id' field; the document id
        // is authoritative, so use it when the field is missing.
        if ((data['id'] ?? '').toString().isEmpty) data['id'] = d.id;
        return ReservationModel.fromMap(data);
      }).where((r) => !r.cancelled).toList();

      // Newest first. A document with a missing timestamp goes last instead of
      // disappearing.
      list.sort((a, b) {
        final at = a.timestamp;
        final bt = b.timestamp;
        return bt.compareTo(at);
      });
      return list;
    });
  }

  /// Audit Fix: Atomic Booking to prevent double-booking race conditions.
  Future<bool> createReservation(ReservationModel r) async {
    try {
      final busRef = _db.collection('buses').doc(r.busId);

      return await _db.runTransaction<bool>((tx) async {
        final snap = await tx.get(busRef);
        if (!snap.exists) return false;

        final data = snap.data()!;
        final rawSeatMap = (data['seatMap'] ?? {}) as Map<String, dynamic>;
        final seatMap = Map<String, String>.from(
          rawSeatMap.map((k, v) => MapEntry(k, v?.toString() ?? '')),
        );

        // 1. Verify seats are actually free inside the transaction
        for (final seat in r.seatNumbers) {
          if ((seatMap[seat] ?? '').isNotEmpty) {
            debugPrint('ðŸ”´ [BOOK] Collision! Seat $seat already taken');
            return false; // Collision! Someone else grabbed it.
          }
        }

        // 2. Reserve the seats
        for (final seat in r.seatNumbers) {
          seatMap[seat] = r.passengerUid;
        }

        final capacity = (data['capacity'] ?? 60) as int;
        final occupied = seatMap.values.where((v) => v.isNotEmpty).length;

        // 3. Update bus and write reservation atomically
        tx.update(busRef, {
          'seatMap': seatMap,
          'available': capacity - occupied,
          'full': capacity - occupied <= 0,
        });

        tx.set(_db.collection('reservations').doc(r.id), r.toMap());

        // 4. Create the pickup request
        final pickup = PickupModel(
          id: 'pk_${r.id}',
          reservationId: r.id,
          busId: r.busId,
          passengerName: r.passengerName,
          seats: r.seats,
          timestamp: DateTime.now(),
        );
        tx.set(_db.collection('pickups').doc(pickup.id), pickup.toMap());

        return true;
      });
    } catch (e, stack) {
      debugPrint('ðŸ”´ [BOOK] FAILED: $e');
      debugPrint('ðŸ”´ [BOOK] Stack: $stack');
      return false;
    }
  }

  Future<void> acceptReservation(String id) async {
    await _db
        .collection('reservations')
        .doc(id)
        .update({'driverAccepted': true});
    await _log('Booking accepted by driver: $id');
  }

  Future<void> cancelReservation(String id, {bool addStrike = false}) async {
    final ref = _db.collection('reservations').doc(id);
    final snap = await ref.get();
    if (!snap.exists) return;
    final data = snap.data()!;
    if (data['cancelled'] == true) return;

    final busId = data['busId'] as String;
    final passengerUid = data['passengerUid'] as String;
    final seats = ((data['seatNumbers'] ?? []) as List)
        .map((e) => e.toString())
        .toList();

    if (seats.isNotEmpty) {
      await freeSeats(busId, seats);
    }

    await ref.update({'cancelled': true});

    if (addStrike && passengerUid.isNotEmpty) {
      final userRef = _db.collection('users').doc(passengerUid);
      final userSnap = await userRef.get();
      if (userSnap.exists) {
        final current = (userSnap.data()!['strikes'] ?? 0) as int;
        await userRef.update({'strikes': current + 1});
        await _log('Strike added to user $passengerUid');
      }
    }

    await _log('Booking cancelled: $id');
  }

  Future<void> declineBookingWithSeatRelease({
    required String reservationId,
    required String busId,
    required List<String> seatNumbers,
    required int busCapacity,
  }) async {
    await _db.collection('reservations').doc(reservationId).update({
      'cancelled': true,
      'driverAccepted': false,
    });

    final ref = _db.collection('buses').doc(busId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final data = snap.data()!;
      final rawSeatMap = (data['seatMap'] ?? {}) as Map<String, dynamic>;
      final seatMap = Map<String, String>.from(
        rawSeatMap.map((k, v) => MapEntry(k, v?.toString() ?? '')),
      );

      for (final seat in seatNumbers) {
        seatMap.remove(seat);
      }

      final capacity = (data['capacity'] ?? busCapacity) as int;
      final occupied = seatMap.values.where((v) => v.isNotEmpty).length;

      tx.update(ref, {
        'seatMap': seatMap,
        'available': capacity - occupied,
        'full': false,
      });
    });

    await _log(
        'Booking declined by driver â€” seats freed: ${seatNumbers.join(", ")}');
  }

  // ==================== SEAT MANAGEMENT HELPERS ====================

  Future<void> freeSeats(String busId, List<String> seatNumbers) async {
    final ref = _db.collection('buses').doc(busId);
    await _db.runTransaction((tx) async {
      final snap = await tx.get(ref);
      if (!snap.exists) return;
      final data = snap.data()!;
      final rawSeatMap = (data['seatMap'] ?? {}) as Map<String, dynamic>;
      final seatMap = Map<String, String>.from(
        rawSeatMap.map((k, v) => MapEntry(k, v?.toString() ?? '')),
      );

      for (final seat in seatNumbers) {
        seatMap.remove(seat);
      }

      final capacity = (data['capacity'] ?? 60) as int;
      final occupied = seatMap.values.where((v) => v.isNotEmpty).length;

      tx.update(ref, {
        'seatMap': seatMap,
        'available': capacity - occupied,
        'full': false,
      });
    });
  }

  Future<void> resetBusSeats(String busId) async {
    final ref = _db.collection('buses').doc(busId);
    final snap = await ref.get();
    if (!snap.exists) return;
    final capacity = (snap.data()!['capacity'] ?? 60) as int;

    await ref.update({
      'seatMap': <String, String>{},
      'available': capacity,
      'full': false,
    });
    await _log('Bus $busId seats reset to $capacity');
  }

  Future<void> resetAllSeatsIfNewDay() async {
    final metaRef = _db.collection('meta').doc('seat_reset');
    final metaSnap = await metaRef.get();

    final now = DateTime.now();
    final todayKey = '${now.year}-${now.month}-${now.day}';

    if (metaSnap.exists) {
      final lastKey = metaSnap.data()?['lastResetDay'] as String?;
      if (lastKey == todayKey) return;
    }

    final buses = await _db.collection('buses').get();
    final batch = _db.batch();
    for (final doc in buses.docs) {
      final capacity = (doc.data()['capacity'] ?? 60) as int;
      batch.update(doc.reference, {
        'seatMap': <String, String>{},
        'available': capacity,
        'full': false,
      });
    }
    await batch.commit();

    await metaRef.set({
      'lastResetDay': todayKey,
      'lastResetAt': now.toIso8601String(),
    });

    await _log('Daily seat reset applied for $todayKey');
  }

  // ==================== PICKUPS ====================

  Stream<List<PickupModel>> streamPickups() {
    return _db
        .collection('pickups')
        .orderBy('timestamp', descending: true)
        .snapshots()
        .map((s) => s.docs.map((d) => PickupModel.fromMap(d.data())).toList());
  }

  Stream<List<PickupModel>> streamPickupsForBus(String busId) {
    return _db
        .collection('pickups')
        .where('busId', isEqualTo: busId)
        .where('status', isEqualTo: 'pending')
        .snapshots()
        .map((s) => s.docs.map((d) => PickupModel.fromMap(d.data())).toList());
  }

  Future<void> createPickup(PickupModel p) async {
    await _db.collection('pickups').doc(p.id).set(p.toMap());
  }

  Future<void> updatePickupStatus(String id, String status) async {
    await _db.collection('pickups').doc(id).update({'status': status});
    await _log('Pickup $id â†’ $status');
  }

  // ==================== ACTIVITY LOGS ====================

  Stream<List<Map<String, dynamic>>> streamLogs() {
    return _db
        .collection('activity_logs')
        .orderBy('timestamp', descending: true)
        .limit(100)
        .snapshots()
        .map((s) => s.docs.map((d) => d.data()).toList());
  }

  Future<void> _log(String action) async {
    await _db.collection('activity_logs').add({
      'action': action,
      'timestamp': DateTime.now().toIso8601String(),
    });
  }

  Future<void> logAction(String action) => _log(action);
}