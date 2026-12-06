// lib/utils/short_id.dart  — NEW FILE
//
// WHY
//   Firestore document ids are 20 random characters. When one of them was
//   pasted into an activity-log sentence the admin feed read like this:
//
//     "Booking accepted by driver: ufgiwfhv9whdf9qhfduAb12"
//
//   Nobody can read that, and it pushed the useful part of the line off the
//   screen. Logs now show the first few characters only:
//
//     "Booking accepted by driver: ufgiwf…"
//
//   Nothing is lost: the full id is still the document key, still in the
//   `reservations` collection and still reachable — this helper only shortens
//   the *text* that goes into `activity_logs.action`.
//
// RULES
//   * Ids that are already short (8 characters or fewer) come back untouched,
//     so hand-made keys such as `bus101` are never chopped for no reason.
//     Anything longer is shortened; pass a bigger `keep:` at a call site if you
//     want more characters kept there.
//   * The ellipsis is a single character (…), not three dots, so the shortened
//     id still reads as one word in the feed.
//   * Empty input returns "-" instead of an empty gap in the sentence.
//
// Used by lib/services/firestore_service.dart, every `_log(...)` that used to
// interpolate a raw id.

/// Shortens a Firestore document id for display in the activity feed.
///
/// `shortId('ufgiwfhv9whdf9qhfduAb12')` → `'ufgiwf…'`
/// `shortId('abc123')`                  → `'abc123'`  (already short)
/// `shortId('')`                        → `'-'`
String shortId(String id, {int keep = 6}) {
  final t = id.trim();
  if (t.isEmpty) return '-';
  if (t.length <= keep + 2) return t;
  return '${t.substring(0, keep)}…';
}

/// Same thing for ids that carry a Firebase-style collection prefix, e.g.
/// `pk_ufgiwfhv9whdf9qhfduAb12` → `pk_ufgiwf…`. The prefix is kept because it
/// is the only part that tells the reader what kind of document it is.
String shortPrefixedId(String id, {int keep = 6}) {
  final t = id.trim();
  final cut = t.indexOf('_');
  if (cut <= 0 || cut > 4) return shortId(t, keep: keep);
  final prefix = t.substring(0, cut + 1);
  final rest = t.substring(cut + 1);
  return '$prefix${shortId(rest, keep: keep)}';
}
