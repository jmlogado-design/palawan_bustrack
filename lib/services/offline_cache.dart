import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/bus_model.dart';

/// Device-local cache of the last bus snapshot, so the tracker still has
/// something to show when the phone loses signal.
///
/// ---------------------------------------------------------------------------
/// ROUND-5 FIX: this cache is now **per account**, not per device.
///
/// You said you test with one phone but log in as every role, including six
/// different bus-personnel accounts. The old cache used one flat key -
/// `bus_cache_<busId>` - so whatever the previous account saw stayed on the
/// disk and was handed to the next account. Log in as driver #4 and the app
/// still showed the positions (and the placeholder Puerto Princesa pin) that
/// driver #1 had cached. That is one of the reasons all six buses looked
/// stacked on a single point on your device.
///
/// Now every entry is namespaced with the account uid, and switching account
/// wipes everyone else's entries.
/// ---------------------------------------------------------------------------
class OfflineCache {
  /// Key layout: `bus_cache_<ownerUid>_<busId>`.
  static const _keyPrefix = 'bus_cache_';

  static String _owner = 'guest';

  /// The account that owns the cache right now.
  static String get owner => _owner;

  /// Call this with the signed-in uid (AuthService does it for you).
  /// Any cache written by a different account is deleted immediately.
  static Future<void> setOwner(String? uid) async {
    final next = (uid == null || uid.trim().isEmpty) ? 'guest' : uid.trim();
    if (next == _owner) return;
    _owner = next;
    await _purgeOtherOwners();
  }

  static String _key(String busId) => '$_keyPrefix${_owner}_$busId';

  /// Delete every `bus_cache_*` entry that does not belong to [owner].
  /// Also removes the un-namespaced keys written by older builds.
  static Future<void> _purgeOtherOwners() async {
    final prefs = await SharedPreferences.getInstance();
    final keep = '$_keyPrefix${_owner}_';
    final doomed = <String>[];
    for (final key in prefs.getKeys().toList()) {
      if (!key.startsWith(_keyPrefix)) continue;
      if (!key.startsWith(keep)) doomed.add(key);
    }
    for (final key in doomed) {
      await prefs.remove(key);
    }
  }

  static Future<void> saveBus(BusModel bus) async {
    // A bus with no GPS fix is not worth caching: it would be re-drawn at the
    // last known / placeholder position the next time the app opens.
    if (!bus.hasLocation) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(bus.id),
      jsonEncode({
        ...bus.toMap(),
        'owner': _owner,
        'cachedAt': DateTime.now().toIso8601String(),
      }),
    );
  }

  static Future<BusModel?> loadBus(String busId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key(busId));
    if (raw == null) return null;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return BusModel.fromMap(map);
    } catch (_) {
      return null;
    }
  }

  static Future<void> saveAll(List<BusModel> buses) async {
    for (final b in buses) {
      await saveBus(b);
    }
  }

  /// Only this account's cached buses are returned.
  static Future<List<BusModel>> loadAll() async {
    final prefs = await SharedPreferences.getInstance();
    final mine = '$_keyPrefix${_owner}_';
    final result = <BusModel>[];
    for (final key in prefs.getKeys().toList()) {
      if (!key.startsWith(mine)) continue;
      final raw = prefs.getString(key);
      if (raw == null) continue;
      try {
        final map = jsonDecode(raw) as Map<String, dynamic>;
        final bus = BusModel.fromMap(map);
        // Guard against junk cached by an older build.
        if (bus.hasLocation) result.add(bus);
      } catch (_) {
        // Corrupt entry: drop it instead of crashing the tracker.
        await prefs.remove(key);
      }
    }
    return result;
  }

  /// Wipe everything. Called on sign-out / account switch.
  static Future<void> clearAll() async {
    final prefs = await SharedPreferences.getInstance();
    for (final key in prefs.getKeys().toList()) {
      if (key.startsWith(_keyPrefix)) await prefs.remove(key);
    }
    _owner = 'guest';
  }
}
