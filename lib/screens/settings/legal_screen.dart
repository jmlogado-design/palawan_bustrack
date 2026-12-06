// lib/screens/settings/legal_screen.dart — NEW FILE (round 9)
//
// Terms and Conditions (the text agreed for this system) + a short privacy
// summary, both reachable from Settings.
//
// Accepting is stored per account in SharedPreferences, so the same phone can
// be used by several accounts without one of them accepting on behalf of the
// others. [TermsView.acceptedFor] answers whether a user has accepted the
// current version; if you change the wording, bump AppInfo.termsVersion and the
// screen asks again.
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/user_model.dart';
import '../../utils/constants.dart';
import '../../widgets/toast_helper.dart';
import 'settings_tab.dart';

/// One numbered section of the Terms.
class TermsSection {
  const TermsSection(this.title, this.body);
  final String title;
  final String body;
}

const List<TermsSection> kTermsSections = [
  TermsSection(
    '1. Purpose of the System',
    'The system is designed to help passengers access available bus '
        'information, view bus locations and routes, check estimated arrival '
        'times, monitor seat availability, and make reservations. It also '
        'helps bus personnel manage passenger reservations and update bus seat '
        'information.',
  ),
  TermsSection(
    '2. Account Use and Security',
    'Users must provide accurate information when creating or using an '
        'account. Each user is responsible for keeping their login credentials '
        'confidential and for activities performed through their account. '
        'Users should not access another person\'s account or use the system '
        'for unauthorized purposes.',
  ),
  TermsSection(
    '3. Bus Location, Routes, and Estimated Arrival Time',
    'The system provides bus location, route information, and estimated time '
        'of arrival (ETA) based on the information available to it. These '
        'details are estimates and may change due to traffic, road conditions, '
        'delays, or other circumstances. Users should not treat the displayed '
        'ETA as a guaranteed arrival time.',
  ),
  TermsSection(
    '4. Internet Connectivity and Estimated Bus Location',
    'Some system features depend on an internet connection and updated '
        'location data. When connectivity is weak or temporarily unavailable, '
        'the system may display the latest available information or an '
        'estimated bus location based on previously recorded data. Information '
        'shown during a connection loss may not reflect the bus\'s actual '
        'current location. New information may become available when the '
        'connection is restored.',
  ),
  TermsSection(
    '5. Seat Availability',
    'The system displays bus seat availability based on recorded reservations '
        'and updates made by authorized bus personnel. Seat information may '
        'change as passengers reserve seats or walk-in passengers are '
        'accommodated. Users should understand that displayed availability '
        'depends on the latest information received by the system.',
  ),
  TermsSection(
    '6. Passenger Reservations',
    'Passengers must provide correct reservation details, including their '
        'destination, number of passengers, and applicable passenger category. '
        'Before completing a reservation, passengers should review the details '
        'and estimated fare shown by the system. A reservation should not be '
        'considered confirmed unless the system indicates that it has been '
        'successfully completed.',
  ),
  TermsSection(
    '7. Passenger Categories and Fare Information',
    'Any passenger category, discount, or fare displayed by the system is '
        'subject to the fare rules and options configured in the application. '
        'Users should provide accurate information when selecting a category. '
        'The displayed fare should be reviewed before completing a '
        'reservation.',
  ),
  TermsSection(
    '8. Responsibilities of Bus Personnel',
    'Bus personnel are expected to review available reservation information '
        'and update seat availability accurately when necessary, including for '
        'walk-in passengers. They should use the system responsibly and provide '
        'correct information to support passenger coordination.',
  ),
  TermsSection(
    '9. Proper Use of the System',
    'Users must not intentionally provide false information, interfere with '
        'system operations, attempt unauthorized access, or misuse the '
        'information provided by the system. The system should be used only for '
        'its intended transportation-related purposes.',
  ),
  TermsSection(
    '10. Privacy and Personal Information',
    'Personal information collected through the system should be used only for '
        'its intended functions, such as account access, reservation '
        'processing, and passenger coordination. Users should avoid sharing '
        'another person\'s personal or reservation information without proper '
        'authorization. The system administrators should handle personal '
        'information in accordance with applicable data privacy requirements.',
  ),
  TermsSection(
    '11. System Availability and Limitations',
    'The availability and accuracy of system information depend on the '
        'system\'s operation, internet connectivity, and the information '
        'supplied or updated by users and bus personnel. Temporary '
        'interruptions, delayed updates, or technical issues may occur. Users '
        'should verify important travel details with the appropriate bus '
        'personnel when necessary.',
  ),
  TermsSection(
    '12. Changes to These Terms',
    'These Terms and Conditions may be updated when necessary to reflect '
        'changes in the system or its functions. Users should review the '
        'displayed terms whenever an updated version is presented.',
  ),
];

/// Where the acceptance of [uid] is stored.
String termsKey(String uid) => 'legal.terms.$uid';
String termsAcceptedAtKey(String uid) => 'legal.terms.$uid.at';

/// True when this account has already accepted the current terms version.
Future<bool> termsAcceptedFor(String uid) async {
  if (uid.isEmpty) return false;
  try {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(termsKey(uid)) == AppInfo.termsVersion;
  } catch (_) {
    return false;
  }
}

/// Records that [uid] accepted the current terms version.
///
/// Round 16: also used by the login-time gate (lib/screens/terms_gate_screen.dart)
/// so both entry points write exactly the same keys - the Settings tab then shows
/// the acceptance as already done.
Future<void> saveTermsAcceptance(String uid) async {
  if (uid.isEmpty) return;
  final prefs = await SharedPreferences.getInstance();
  await prefs.setString(termsKey(uid), AppInfo.termsVersion);
  await prefs.setString(
      termsAcceptedAtKey(uid), DateTime.now().toIso8601String());
}

class LegalScreen extends StatefulWidget {
  const LegalScreen({
    super.key,
    required this.user,
    this.initialTab = 0,
  });

  final AppUser user;

  /// 0 = Terms and Conditions, 1 = Privacy policy.
  final int initialTab;

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.initialTab.clamp(0, 1),
  );

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Legal'),
        bottom: TabBar(
          controller: _tabs,
          labelColor: Colors.white,
          unselectedLabelColor: Colors.white70,
          indicatorColor: Colors.white,
          tabs: const [
            Tab(text: 'Terms'),
            Tab(text: 'Privacy'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabs,
        children: [
          TermsView(user: widget.user),
          const PrivacyView(),
        ],
      ),
    );
  }
}

// ======================================================================
//  Terms and Conditions
// ======================================================================
class TermsView extends StatefulWidget {
  const TermsView({super.key, required this.user});
  final AppUser user;

  @override
  State<TermsView> createState() => _TermsViewState();
}

class _TermsViewState extends State<TermsView> {
  bool _agreed = false;
  bool _alreadAccepted = false;
  String? _acceptedAt;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final v = prefs.getString(termsKey(widget.user.uid));
      final at = prefs.getString(termsAcceptedAtKey(widget.user.uid));
      if (!mounted) return;
      setState(() {
        _alreadAccepted = v == AppInfo.termsVersion;
        _acceptedAt = at;
        _agreed = _alreadAccepted;
      });
    } catch (_) {
      // No storage available: the accept button simply stays enabled.
    }
  }

  Future<void> _accept() async {
    if (_busy) return;
    setState(() => _busy = true);
    final now = DateTime.now();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(termsKey(widget.user.uid), AppInfo.termsVersion);
      await prefs.setString(
          termsAcceptedAtKey(widget.user.uid), now.toIso8601String());
      if (!mounted) return;
      setState(() {
        _alreadAccepted = true;
        _acceptedAt = now.toIso8601String();
      });
      ToastHelper.show(context, 'Terms accepted — thank you',
          type: ToastType.success);
    } catch (e) {
      if (!mounted) return;
      ToastHelper.show(context, 'Could not save: $e', type: ToastType.error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _decline() {
    ToastHelper.show(
      context,
      'You can keep reading the Terms. Without accepting them you may not use '
      'the reservation features.',
      type: ToastType.warning,
    );
  }

  String get _acceptedLabel {
    final raw = _acceptedAt;
    if (raw == null) return 'Accepted';
    final d = DateTime.tryParse(raw);
    if (d == null) return 'Accepted';
    final local = d.toLocal();
    final mm = local.month.toString().padLeft(2, '0');
    final dd = local.day.toString().padLeft(2, '0');
    return 'Accepted on ${local.year}-$mm-$dd';
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            children: [
              const Text(
                'TERMS AND CONDITIONS',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: AppColors.textPrimary,
                  letterSpacing: 0.4,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${AppInfo.name} · Effective ${AppInfo.termsEffective}',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surfaceLight,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Text(
                      'Welcome to the Bus Tracking and Passenger Management '
                      'System for Public Transportation',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    SizedBox(height: 8),
                    Text(
                      'Please read these Terms and Conditions carefully before '
                      'using the system. By checking the agreement box and '
                      'tapping Accept, you confirm that you have read, '
                      'understood, and agreed to follow these terms.',
                      style: TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              for (final s in kTermsSections) ...[
                const SizedBox(height: 14),
                Text(
                  s.title,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: AppColors.primary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  s.body,
                  style: const TextStyle(
                    fontSize: 12,
                    height: 1.5,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              const Text(
                'AGREEMENT',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'By checking the box below and tapping Accept, you confirm that '
                'you have read and understood these Terms and Conditions and '
                'agree to use the system responsibly.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.5,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),

        // ---------------- Accept / decline bar ----------------
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            border: Border(top: BorderSide(color: AppColors.divider)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: _alreadAccepted
                      ? null
                      : () => setState(() => _agreed = !_agreed),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Icon(
                          _agreed
                              ? Icons.check_box
                              : Icons.check_box_outline_blank,
                          size: 20,
                          color: _alreadAccepted
                              ? AppColors.success
                              : AppColors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _alreadAccepted
                                ? _acceptedLabel
                                : 'I have read and agree to the Terms and '
                                    'Conditions',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: _alreadAccepted
                                  ? AppColors.success
                                  : AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _alreadAccepted ? null : _decline,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.textSecondary,
                          side: const BorderSide(color: AppColors.border),
                        ),
                        child: const Text('Decline'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: (_busy || _alreadAccepted || !_agreed)
                            ? null
                            : _accept,
                        child: Text(_alreadAccepted ? 'Accepted' : 'Accept'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ======================================================================
//  Privacy policy (short, matches section 10 of the Terms)
// ======================================================================
class PrivacyView extends StatelessWidget {
  const PrivacyView({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: const [
        Text(
          'PRIVACY POLICY',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: AppColors.textPrimary,
            letterSpacing: 0.4,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'Effective ${AppInfo.termsEffective}',
          style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        SizedBox(height: 16),
        _Block(
          title: 'What the app stores',
          lines: [
            'Account details you provide: display name, username, email or '
                'phone number, and your role (passenger, bus personnel, admin).',
            'Reservations: the bus, seats, boarding and drop-off barangay, '
                'passenger category, fare and the time you booked.',
            'Device preference: whether you chose to stay signed in.',
          ],
        ),
        _Block(
          title: 'Location data',
          lines: [
            'Passengers: your position is stored ONLY while you switch on '
                '"I\'m waiting for the bus". It is stored with your name, seat '
                'count and boarding point, and it is visible to the personnel '
                'of that bus only. Switching the button off deletes it; if your '
                'phone stops sending updates it disappears by itself after 6 '
                'minutes.',
            'Bus personnel: while a trip is running, the device sends the bus '
                'position every 15 seconds. Broadcasting stops when the trip is '
                'ended or the account signs out.',
            'The app never records a location in the background when a trip is '
                'not running and no waiting switch is on.',
          ],
        ),
        _Block(
          title: 'Who can see it',
          lines: [
            'Passengers can see their own bookings; bus personnel can see the '
                'reservations and waiting passengers of their own bus; '
                'administrators can see accounts, buses and system logs.',
            'Do not share another person\'s reservation or location with '
                'others without permission.',
          ],
        ),
        _Block(
          title: 'Keeping your account safe',
          lines: [
            'Keep your password private. Signing out stops location sharing and '
                'removes any position this account shared with a bus crew.',
            'On a shared phone, always sign out from Settings when you are '
                'finished.',
          ],
        ),
        _Block(
          title: 'Questions',
          lines: [
            'For questions about your data, contact your bus operator or the '
                'system administrator.',
          ],
        ),
        SizedBox(height: 10),
        Text(
          'This summary follows section 10 (Privacy and Personal Information) '
          'of the Terms and Conditions.',
          style: TextStyle(fontSize: 11, color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _Block extends StatelessWidget {
  const _Block({required this.title, required this.lines});
  final String title;
  final List<String> lines;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.primary,
            ),
          ),
          const SizedBox(height: 4),
          for (final l in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('• ', style: TextStyle(fontSize: 12)),
                  Expanded(
                    child: Text(
                      l,
                      style: const TextStyle(
                        fontSize: 12,
                        height: 1.45,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
