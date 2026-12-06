// lib/screens/terms_gate_screen.dart — NEW FILE (round 16)
//
// "agree on terms and conditions on login and apply the privacy"
//
// Shown ONCE per account, straight after a successful sign-in (email or Google),
// before the app opens the dashboard. The account cannot reach the app until both
// boxes are ticked:
//
//   [x] I have read and agree to the Terms and Conditions
//   [x] I understand the Privacy Policy, including that my location is shared
//       with the bus crew only while "I'm waiting for the bus" is switched on
//
// The wording of the full documents lives in lib/screens/settings/legal_screen.dart
// (round 9) and is opened from here, so there is exactly one copy of the text.
// Acceptance is stored per-account with the same keys the Settings tab reads, so
// a second person signing in on the shared phone has to accept it themselves.
import 'package:flutter/material.dart';

import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../utils/constants.dart';
import '../widgets/toast_helper.dart';
import 'settings/legal_screen.dart';
import 'settings/settings_tab.dart' show AppInfo;

class TermsGateScreen extends StatefulWidget {
  const TermsGateScreen({
    super.key,
    required this.user,
    required this.continueTo,
    this.onAccepted,
  });

  final AppUser user;

  /// The screen to open once the account has agreed (the portal home).
  final WidgetBuilder continueTo;

  /// Test hook: called instead of navigating when provided.
  final void Function(BuildContext)? onAccepted;

  @override
  State<TermsGateScreen> createState() => _TermsGateScreenState();
}

class _TermsGateScreenState extends State<TermsGateScreen> {
  bool _terms = false;
  bool _privacy = false;
  bool _busy = false;

  bool get _canContinue => _terms && _privacy && !_busy;

  Future<void> _accept() async {
    if (!_canContinue) return;
    setState(() => _busy = true);
    try {
      await saveTermsAcceptance(widget.user.uid);
      if (!mounted) return;
      if (widget.onAccepted != null) {
        widget.onAccepted!(context);
        return;
      }
      final target = widget.continueTo;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (ctx) => target(ctx)),
      );
    } catch (e) {
      if (!mounted) return;
      ToastHelper.show(context, 'Could not save your agreement. Try again.',
          type: ToastType.error);
      debugPrint('terms gate save failed: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _cancel() async {
    // Declining means not using this account on this phone.
    await AuthService().signOut();
    if (!mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/', (r) => false);
  }

  void _openLegal(int tab) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => LegalScreen(user: widget.user, initialTab: tab),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.user.displayName.trim().isEmpty
        ? widget.user.username
        : widget.user.displayName;

    return Scaffold(
      backgroundColor: AppColors.bgLight,
      appBar: AppBar(
        title: const Text('Before you continue'),
        automaticallyImplyLeading: false,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 18, 18, 28),
        children: [
          Text(
            'Welcome, $name',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${AppInfo.name} needs your agreement before it can show you buses, '
            'seats and bookings.',
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 18),

          _Section(
            icon: Icons.description_outlined,
            title: 'Terms and Conditions',
            subtitle: 'Effective ${AppInfo.termsEffective} · version '
                '${AppInfo.termsVersion}',
            body: 'Booking rules, seat holds, cancellation and the strike rule '
                'for no-shows, and the duties of both passengers and bus '
                'personnel.',
            onRead: () => _openLegal(0),
            checked: _terms,
            checkLabel: 'I have read and agree to the Terms and Conditions',
            onChanged: (v) => setState(() => _terms = v),
          ),
          const SizedBox(height: 12),
          _Section(
            icon: Icons.shield_outlined,
            title: 'Privacy Policy',
            subtitle: 'What is collected, and when',
            body: 'Your location is shared with the crew of the bus you are '
                'waiting for only while "I\'m waiting for the bus" is switched '
                'on, and it is removed when you switch it off or sign out. It is '
                'never sold or shared with other passengers.',
            onRead: () => _openLegal(1),
            checked: _privacy,
            checkLabel: 'I understand and accept the Privacy Policy',
            onChanged: (v) => setState(() => _privacy = v),
          ),
          const SizedBox(height: 20),

          SizedBox(
            width: double.infinity,
            child: ElevatedButton(
              onPressed: _canContinue ? _accept : null,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.border,
                padding: const EdgeInsets.symmetric(vertical: 15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              child: _busy
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : const Text(
                      'Agree and continue',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
            ),
          ),
          const SizedBox(height: 8),
          if (!_canContinue)
            const Text(
              'Tick both boxes to continue.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          const SizedBox(height: 4),
          TextButton(
            onPressed: _busy ? null : _cancel,
            child: const Text('I do not agree — sign out'),
          ),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.body,
    required this.onRead,
    required this.checked,
    required this.checkLabel,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String body;
  final VoidCallback onRead;
  final bool checked;
  final String checkLabel;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: AppColors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: AppColors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: 11, color: AppColors.textSecondary),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: onRead,
                child: const Text('Read'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: const TextStyle(
              fontSize: 12,
              height: 1.45,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          CheckboxListTile(
            value: checked,
            onChanged: (v) => onChanged(v ?? false),
            dense: true,
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: AppColors.primary,
            title: Text(
              checkLabel,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
