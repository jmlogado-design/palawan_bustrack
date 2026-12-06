// lib/services/passenger_location_service.dart — NEW FILE
//
// Shares a passenger's position with the personnel of ONE bus — the bus they
// actually have a booking on — and only while they pressed
// "I'm waiting for the bus".
//
// Firestore layout
// ----------------
//   passenger_locations/{uid}_{busId}
//     { uid, name, busId, seats, fromBarangay, toBarangay,
//       lat, lon, accuracy, updatedAt, status }
//
//   * one document per (passenger, bus) pair, so a passenger with two bookings
//     never leaks one into the other;
//   * `status: 'waiting'` means "let the driver see me";
//   * pressing the button again deletes the document — nothing is left behind;
//   * a ping older than PassengerPing.maxAge (6 min) is hidden by the apps, so a
//     phone that dies does not leave a ghost pin on the driver's map.
//
// Required Firestore rules are in README_PASSENGER_MAP.txt.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/passenger_ping.dart';

class PassengerLocationService {
  PassengerLocationService({
    FirebaseFirestore? database,
    this.streamOverride,
  }) : _db = database ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  /// Tests / previews only: replaces the Firestore listener. Leave null in the
  /// app so the real `passenger_locations` query is used.
  final Stream<List<PassengerPing>> Function(String busId)? streamOverride;

  static const String collection = 'passenger_locations';

  String _docId(String uid, String busId) => '${uid}_$busId';

  DocumentReference<Map<String, dynamic>> _doc(String uid, String busId) =>
      _db.collection(collection).doc(_docId(uid, busId));

  /// The passenger pressed "I'm waiting for the bus".
  Future<void> startWaiting({
    required String uid,
    required String name,
    required String busId,
    required double lat,
    required double lon,
    int seats = 1,
    String fromBarangay = '',
    String toBarangay = '',
    double accuracy = 0,
  }) async {
    if (uid.isEmpty || busId.isEmpty) return;
    if (lat == 0 && lon == 0) return; // no GPS fix -> do not publish a dot
    if (lat.abs() > 90 || lon.abs() > 180) return;

    await _doc(uid, busId).set({
      'uid': uid,
      'name': name,
      'busId': busId,
      'seats': seats,
      'fromBarangay': fromBarangay,
      'toBarangay': toBarangay,
      'lat': lat,
      'lon': lon,
      'accuracy': accuracy,
      'updatedAt': DateTime.now().toIso8601String(),
      'status': 'waiting',
    }, SetOptions(merge: true));
  }

  /// Is this phone still sharing its position with [busId]?
  ///
  /// Used by the ticket screen to restore the switch after a tab change or an
  /// app restart, so the UI and Firestore never disagree.
  Future<bool> isWaiting({required String uid, required String busId}) async {
    if (uid.isEmpty || busId.isEmpty) return false;
    try {
      final snap = await _doc(uid, busId).get();
      final data = snap.data();
      if (data == null) return false;
      return PassengerPing.fromMap(data).isVisibleAt(DateTime.now());
    } catch (_) {
      // Permission problem or offline: treat as "not sharing" - the safer of
      // the two answers.
      return false;
    }
  }

  /// Keep the pin fresh while the passenger keeps waiting.
  Future<bool> refresh({
    required String uid,
    required String busId,
    required double lat,
    required double lon,
    double accuracy = 0,
  }) async {
    if (lat == 0 && lon == 0) return false;
    if (lat.abs() > 90 || lon.abs() > 180) return false;
    try {
      // NOTE: `status` is deliberately NOT written here. If the driver already
      // marked this passenger as picked up, a position refresh must not put the
      // pin back on his map. The passenger re-arms it by switching sharing off
      // and on again.
      await _doc(uid, busId).update({
        'lat': lat,
        'lon': lon,
        'accuracy': accuracy,
        'updatedAt': DateTime.now().toIso8601String(),
      });
      return true;
    } catch (_) {
      // Document gone (e.g. signed out on another screen): nothing to refresh.
      return false;
    }
  }

  /// The passenger stopped waiting / cancelled: remove the pin completely.
  Future<void> stopWaiting({
    required String uid,
    required String busId,
  }) async {
    try {
      await _doc(uid, busId).delete();
    } catch (_) {
      // Already gone: fine.
    }
  }

  /// Remove EVERY ping this account ever published.
  ///
  /// Called on sign-out. On the shared test phone the passenger and the driver
  /// are the same installation, so the previous account must not leave its
  /// position behind for the next one to see.
  Future<void> clearMine(String uid) async {
    if (uid.isEmpty) return;
    try {
      final snap = await _db
          .collection(collection)
          .where('uid', isEqualTo: uid)
          .get();
      for (final doc in snap.docs) {
        await doc.reference.delete();
      }
    } catch (_) {
      // Offline or rules denied: the 6-minute expiry still hides the pin.
    }
  }

  /// The driver picked the passenger up (or dismissed them).
  Future<void> markPickedUp({
    required String uid,
    required String busId,
  }) async {
    try {
      await _doc(uid, busId).update({
        'status': 'pickedUp',
        'updatedAt': DateTime.now().toIso8601String(),
      });
    } catch (_) {
      // Already gone: fine.
    }
  }

  /// ROUND-38 — the crew's own view of who is waiting for [busId].
  ///
  /// Same query as [streamWaitingForBus], with one difference that matters to
  /// the driver: [includeStale] keeps a ping whose phone stopped refreshing
  /// (up to [maxAgeShown]) and lets the screen mark it as "not refreshing".
  /// A passenger whose screen slept is still standing at that stop; hiding the
  /// pin made the crew believe nobody was waiting at all.
  static const Duration maxAgeShown = Duration(minutes: 30);

  Stream<List<PassengerPing>> streamPingsForBus(
    String busId, {
    bool includeStale = false,
  }) {
    final id = busId.trim();
    if (id.isEmpty) {
      return const Stream<List<PassengerPing>>.empty();
    }

    return _db
        .collection(collection)
        .where('busId', isEqualTo: id)
        .snapshots()
        .map((snap) {
      final now = DateTime.now();
      final list = snap.docs
          .where((d) => d.data() != null)
          .map((d) => PassengerPing.fromMap(d.data()!))
          .where((p) {
        if (!p.isWaiting || !p.hasLocation) return false;
        if (!p.isStaleAt(now)) return true;
        if (!includeStale) return false;
        // Keep it only while it is recent enough to still mean something.
        return now.difference(p.updatedAt) <= maxAgeShown;
      }).toList();
      list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    });
  }

  /// Everything the personnel of [busId] is allowed to see, newest first.
  ///
  /// Only `waiting` pings that are still fresh are returned, so the map never
  /// shows a passenger who closed the app ten minutes ago.
  Stream<List<PassengerPing>> streamWaitingForBus(String busId) {
    final override = streamOverride;
    if (override != null) return override(busId);
    if (busId.isEmpty) return const Stream<List<PassengerPing>>.empty();

    return _db
        .collection(collection)
        .where('busId', isEqualTo: busId)
        .snapshots()
        .map((snap) {
      final now = DateTime.now();
      final list = snap.docs
          // data() is nullable in cloud_firestore 6.x - a deleted document
          // mid-stream yields null, which must not crash the driver's map.
          .where((d) => d.data() != null)
          .map((d) => PassengerPing.fromMap(d.data()!))
          .where((p) => p.isVisibleAt(now))
          .toList();
      list.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
      return list;
    });
  }
}
