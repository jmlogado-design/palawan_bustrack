// lib/seed_beta_data.dart  — NEW FILE (run once, then it just sits there)
//
// WHAT IT DOES
//   Writes the 60 beta-test passengers (28 + 29 October 2026, Brooke's Point
//   only, buses 101 and 202) into your Firestore `reservations` collection as
//   ordinary documents, plus two `activity_logs` lines that say the set is demo
//   data. After it finishes you can close the window — the data stays in
//   Firestore for good, on every phone that opens the app.
//
// WHY IT IS SAFE
//   * It only ever calls `.set()` on documents whose ids start with `beta-`.
//     Running it twice overwrites the same 60 documents instead of creating a
//     second set, so you can never end up with 120 passengers.
//   * It NEVER writes to `buses`. Seat maps, availability, GPS, capacity and
//     trip state of bus 101 / 202 are untouched, so no real seat is blocked.
//   * Nothing is deleted. Even if you want the demo data gone, do it in the
//     Firestore console — this tool has no delete path at all.
//
// IF THE WRITE IS REFUSED  ("Missing or insufficient permissions")
//   That is your Firestore security rules, not the data. Your rules let anyone
//   READ (that is how the bus list was found) but only a signed-in user WRITE.
//   The screen then asks for the email + password of your ADMIN account and
//   writes the data as that user. Nothing is weakened, no rule is edited.
//   Alternative if you would rather not type a password: Firebase console ->
//   Firestore -> Rules -> temporarily `allow read, write: if true;` -> Publish
//   -> run this again -> put your real rules back.
//
// HOW TO RUN (from C:\dev\palawan_bustrack)
//   flutter run -d chrome -t lib\seed_beta_data.dart
//   ...or on your phone:
//   flutter run -d R92W70H9PXH -t lib\seed_beta_data.dart
//
// WHY THIS FILE LIVES IN lib\ AND NOT IN tool\
//   With `-t tool\...` the web compiler rewrites the entry point to
//   org-dartlang-app:///seed_beta_data.dart, and a relative import that climbs
//   out of the folder (`../lib/firebase_options.dart`) then points at
//   org-dartlang-app:///lib/firebase_options.dart — which does not exist, so
//   the build dies with "File not found". Sitting inside lib\ next to the files
//   it imports, the same imports resolve normally.
//
// Public entry: main() -> SeedApp.
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Plain relative imports: this file sits inside lib\, next to these two.
import 'firebase_options.dart';
import 'utils/demo_seed.dart';
import 'utils/short_id.dart';

// Set this to true if you want a dry run first (counts only, writes nothing).
const bool kDryRun = false;

void main() {
  runApp(const SeedApp());
}

/// One line in the checklist on screen.
class SeedLine {
  SeedLine(this.text, {this.ok = true});
  final String text;
  final bool ok;
}

class SeedApp extends StatefulWidget {
  const SeedApp({super.key});

  @override
  State<SeedApp> createState() => _SeedAppState();
}

class _SeedAppState extends State<SeedApp> {
  final List<SeedLine> _lines = [];
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();

  DemoDataset? _data;
  bool _busy = true;
  bool _done = false;

  /// True when Firestore refused the write and the admin has to sign in.
  bool _needLogin = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _say(String text, {bool ok = true}) {
    debugPrint(text);
    if (!mounted) return;
    setState(() => _lines.add(SeedLine(text, ok: ok)));
  }

  /// Firestore throws FirebaseException(code: 'permission-denied'); a stub or a
  /// wrapped platform error may only carry the text, so match on both.
  static bool _isPermissionDenied(Object e) {
    final s = e.toString().toLowerCase();
    return s.contains('permission-denied') ||
        s.contains('insufficient permissions') ||
        s.contains('permission denied');
  }

  // -------------------------------------------------------------------------
  // 1. connect, find the buses, build the 60 records
  // -------------------------------------------------------------------------
  Future<void> _start() async {
    setState(() {
      _busy = true;
      _done = false;
    });
    try {
      _say('Starting beta seed${kDryRun ? " (DRY RUN - nothing is written)" : ""}');

      WidgetsFlutterBinding.ensureInitialized();
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      _say('Firebase connected.');

      final db = FirebaseFirestore.instance;

      // Which buses really exist? We look for a plate containing "101" and one
      // containing "202", so the demo reservations point at real documents.
      List<DemoSeedBus> fleet = List<DemoSeedBus>.from(DemoSeed.defaultBuses);
      try {
        final snap = await db.collection('buses').get();
        final docs = snap.docs;
        _say('Found ${docs.length} bus document(s) in Firestore.');
        for (var i = 0; i < 2; i++) {
          final want = i == 0 ? '101' : '202';
          final match = docs.where((d) {
            final m = d.data() ?? const <String, dynamic>{};
            return '${m['plate'] ?? ''}'.contains(want);
          }).toList();
          if (match.isEmpty) {
            _say('No bus plate containing "$want" - using the fallback '
                '"${DemoSeed.defaultBuses[i].plate}".', ok: false);
            continue;
          }
          final d = match.first.data() ?? const <String, dynamic>{};
          fleet[i] = DemoSeedBus(
            id: match.first.id,
            plate: '${d['plate'] ?? DemoSeed.defaultBuses[i].plate}',
            route:
                '${d['route'] ?? d['routeName'] ?? DemoSeed.defaultBuses[i].route}',
          );
          _say('Bus "$want" -> ${fleet[i].plate} (${shortId(fleet[i].id)})');
        }
      } catch (e) {
        _say('Could not read buses ($e) - using fallback names.', ok: false);
      }

      final data = buildDemoDataset(buses: fleet);
      _data = data;
      _say('Built ${data.bookings} bookings, ${data.totalSeats} passengers, '
          '${data.busDays} bus-days.');
      _say('Types: ${data.typeCounts} | revenue '
          'P${data.revenue.toStringAsFixed(2)}');

      if (kDryRun) {
        for (final r in data.reservations.take(5)) {
          _say('  ${r.id} ${r.data['fromBarangay']} -> '
              '${r.data['toBarangay']} P${r.data['fare']}');
        }
        _say('DRY RUN complete - nothing written. Set kDryRun = false to write.');
        if (mounted) {
          setState(() {
            _done = true;
            _busy = false;
          });
        }
        return;
      }

      _say('Fares were calculated by your own FareService (road km x rate, '
          'student/senior/PWD discount applied).');

      await _write();
    } catch (e, st) {
      _say('FAILED: $e', ok: false);
      debugPrint('$st');
      if (mounted) {
        setState(() {
          _busy = false;
          _done = true;
        });
      }
    }
  }

  // -------------------------------------------------------------------------
  // 2. sign in (only if needed) and write
  // -------------------------------------------------------------------------
  Future<void> _write() async {
    final data = _data;
    if (data == null) return;
    if (mounted) setState(() => _busy = true);

    final db = FirebaseFirestore.instance;
    final me = FirebaseAuth.instance.currentUser;

    try {
      final batch = db.batch();
      for (final r in data.reservations) {
        batch.set(db.collection('reservations').doc(r.id), r.data);
      }
      for (final l in data.logs) {
        batch.set(db.collection('activity_logs').doc(l.id), l.data);
      }
      await batch.commit();
      _say('Wrote ${data.reservations.length} reservations and '
          '${data.logs.length} activity log line(s)'
          '${me == null ? "" : " as ${me.email ?? me.uid}"}.');
    } catch (e) {
      if (_isPermissionDenied(e)) {
        _say('Firestore refused the write: $e', ok: false);
        _say('Not a data problem - your rules allow public reads but only a '
            'signed-in user may write.', ok: false);
        if (me == null) {
          _say('Sign in below with your ADMIN email and password; the write '
              'will be retried as that account.', ok: false);
        } else {
          _say('You are signed in as ${me.email ?? me.uid}, but this account is '
              'still not allowed to write. Use the admin account '
              '(users/{uid}.role == "admin"), or set the rules to '
              '`allow read, write: if true;` for one minute.', ok: false);
        }
        if (mounted) {
          setState(() {
            _needLogin = me == null;
            _busy = false;
          });
        }
        return;
      }
      _say('FAILED while writing: $e', ok: false);
      if (mounted) {
        setState(() {
          _busy = false;
          _done = true;
        });
      }
      return;
    }

    // ---- read back, so the screen proves it landed ----------------------
    try {
      final check = await db
          .collection('reservations')
          .where('seed', isEqualTo: 'beta-2026-10')
          .get();
      var seats = 0;
      final plates = <String>{};
      final froms = <String>{};
      for (final d in check.docs) {
        final m = d.data() ?? const <String, dynamic>{};
        seats += (m['seats'] as num?)?.toInt() ?? 0;
        plates.add('${m['busPlate']}');
        froms.add('${m['fromBarangay']}');
      }
      _say('Read back ${check.docs.length} document(s), $seats passenger(s), '
          'plates $plates.');
      _say('Boarding stops: ${froms.length} Brooke\'s Point barangays.');

      if (check.docs.length == 60 && seats == 60) {
        _say('DONE - the beta data is permanent in Firestore.');
        _say('Open admin > Reports, range "30 days" or "All time".');
      } else {
        _say('WARNING: expected 60 documents / 60 passengers, found '
            '${check.docs.length} / $seats. Run it again.', ok: false);
      }
      _say('Buses were NOT touched: seat maps and live GPS are unchanged.');
    } catch (e) {
      _say('Data was written, but the read-back failed ($e). Check admin > '
          'Reports to confirm.', ok: false);
    }

    if (mounted) {
      setState(() {
        _needLogin = false;
        _busy = false;
        _done = true;
      });
    }
  }

  Future<void> _signInAndWrite() async {
    final email = _email.text.trim();
    final password = _password.text;
    if (email.isEmpty || password.isEmpty) {
      _say('Type the admin email and password first.', ok: false);
      return;
    }
    setState(() => _busy = true);
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user?.uid ?? '';
      _say('Signed in as ${cred.user?.email ?? uid} (uid ${shortId(uid)}).');

      // Show the role the rules are likely to look at.
      try {
        final snap = await FirebaseFirestore.instance
            .collection('users')
            .doc(uid)
            .get();
        final role = '${snap.data()?['role'] ?? '(no role field)'}';
        _say('users/${shortId(uid)}.role = $role',
            ok: role == 'admin');
      } catch (e) {
        _say('Could not read your user document ($e) - continuing.', ok: false);
      }

      setState(() => _needLogin = false);
      _password.clear();
      await _write();
    } on FirebaseAuthException catch (e) {
      _say('Sign-in failed (${e.code}): ${_authHint(e.code)}', ok: false);
    } catch (e) {
      _say('Sign-in failed: $e', ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  static String _authHint(String code) => switch (code) {
        'wrong-password' || 'invalid-credential' =>
          'the password is wrong for that email.',
        'user-not-found' => 'there is no account with that email.',
        'invalid-email' => 'that is not a valid email address.',
        'too-many-requests' => 'too many attempts - wait a minute.',
        'operation-not-allowed' =>
          'email/password sign-in is disabled in Firebase console > '
              'Authentication > Sign-in method.',
        'network-request-failed' => 'no internet connection.',
        _ => 'see Firebase console > Authentication.',
      };

  // -------------------------------------------------------------------------
  // UI
  // -------------------------------------------------------------------------
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF079CE8)),
        useMaterial3: true,
      ),
      home: Scaffold(
        backgroundColor: const Color(0xFFF3F7FA),
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      _done ? Icons.check_circle : Icons.hourglass_top,
                      color: _done
                          ? const Color(0xFF2E7D32)
                          : const Color(0xFF079CE8),
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    const Text(
                      'Beta data seeder',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF10222B),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                const Text(
                  '60 passengers - 28 & 29 Oct 2026 - Brooke\'s Point - '
                  'buses 101 / 202',
                  style: TextStyle(fontSize: 12, color: Color(0xFF5B7785)),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE1EAF0)),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: ListView.builder(
                      itemCount: _lines.length,
                      itemBuilder: (_, i) {
                        final l = _lines[i];
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(
                                l.ok ? Icons.check : Icons.error_outline,
                                size: 16,
                                color: l.ok
                                    ? const Color(0xFF2E7D32)
                                    : const Color(0xFFC62828),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  l.text,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.35,
                                    color: Color(0xFF10222B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
                ),
                if (_needLogin) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: const Color(0xFFE1EAF0)),
                    ),
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Sign in to write the data',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF10222B),
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Use the same admin account you use for the admin '
                          'tabs. Nothing is weakened: your rules stay as they '
                          'are, the write is simply made as you.',
                          style: TextStyle(
                            fontSize: 11.5,
                            height: 1.3,
                            color: Color(0xFF5B7785),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _email,
                          keyboardType: TextInputType.emailAddress,
                          decoration: const InputDecoration(
                            labelText: 'Admin email',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: _password,
                          obscureText: true,
                          onSubmitted: (_) => _signInAndWrite(),
                          decoration: const InputDecoration(
                            labelText: 'Password',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _busy ? null : _signInAndWrite,
                            icon: const Icon(Icons.login, size: 18),
                            label: Text(_busy
                                ? 'Working...'
                                : 'Sign in and write the 60 passengers'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_done && !_needLogin) ...[
                  const SizedBox(height: 12),
                  const Text(
                    'You can close this window now.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF5B7785)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
