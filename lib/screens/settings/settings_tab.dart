// lib/screens/settings/settings_tab.dart — NEW FILE (round 9)
//
// The Settings tab, shared by all three portals:
//   * passenger  -> 5th tab of PassengerHome
//   * driver     -> 5th tab of DriverHome
//   * admin      -> gear icon in the AppBar (its nav bar already has 5 items)
//
// It only contains things this app can actually honour. Nothing here is
// decoration: "Stay signed in" really writes the preference the sign-in screen
// reads, the location row really describes the "I'm waiting" switch, and the
// legal screens carry the agreed Terms and Conditions + a privacy summary.
import 'package:flutter/material.dart';

import '../../models/user_model.dart';
import '../../services/auth_service.dart';
import '../../utils/constants.dart';
// Sign out moved to lib/screens/profile_screen.dart (round 12).
import '../../widgets/toast_helper.dart';
import '../change_password_screen.dart';
import 'help_screens.dart';
import 'legal_screen.dart';

/// Single place to change the details shown in Settings.
class AppInfo {
  static const String name = 'Palawan BusTrack';
  static const String tagline = 'Bus tracking & passenger management';
  static const String version = '1.0.0';
  static const String build = '1';

  /// Bump this when the Terms change; users are then asked to accept again.
  static const String termsVersion = '1.0';
  static const String termsEffective = '27 October 2026';
}

/// Usable as a tab body, or pushed as a page (see [SettingsScreen]).
class SettingsTab extends StatefulWidget {
  const SettingsTab({super.key, required this.user});

  final AppUser user;

  @override
  State<SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<SettingsTab> {
  bool _staySignedIn = true;
  bool _loaded = false;

  AppUser get _user => widget.user;

  String get _roleLabel => switch (_user.role) {
        UserRole.passenger => 'Passenger',
        UserRole.driver => 'Bus Personnel',
        UserRole.admin => 'Administrator',
      };

  IconData get _roleIcon => switch (_user.role) {
        UserRole.passenger => Icons.person_outline,
        UserRole.driver => Icons.directions_bus_outlined,
        UserRole.admin => Icons.admin_panel_settings_outlined,
      };

  @override
  void initState() {
    super.initState();
    _loadStaySignedIn();
  }

  Future<void> _loadStaySignedIn() async {
    try {
      final v = await AuthService().isStaySignedInEnabled();
      if (!mounted) return;
      setState(() {
        _staySignedIn = v;
        _loaded = true;
      });
    } catch (_) {
      if (mounted) setState(() => _loaded = true);
    }
  }

  Future<void> _setStaySignedIn(bool value) async {
    setState(() => _staySignedIn = value);
    try {
      await AuthService().setStaySignedIn(value);
      if (!mounted) return;
      ToastHelper.show(
        context,
        value
            ? 'You will stay signed in on this device'
            : 'You will be asked to sign in every time',
        type: ToastType.success,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _staySignedIn = !value);
      ToastHelper.show(context, 'Could not save the setting: $e',
          type: ToastType.error);
    }
  }

  void _showAccountDetails() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _detailRow('Name', _user.displayName),
            _detailRow('Username', '@${_user.username}'),
            if (_user.email != null) _detailRow('Email', _user.email!),
            _detailRow('Role', _roleLabel),
            if (_user.role == UserRole.passenger)
              _detailRow('Strikes', '${_user.strikes}'),
            _detailRow('User ID', _user.uid),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _detailRow(String label, String value) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 78,
              child: Text(label,
                  style: const TextStyle(
                      fontSize: 12, color: AppColors.textSecondary)),
            ),
            Expanded(
              child: SelectableText(
                value,
                style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary),
              ),
            ),
          ],
        ),
      );

  void _showLocationInfo() {
    final isPassenger = _user.role == UserRole.passenger;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Location sharing'),
        content: Text(
          isPassenger
              ? 'Your position is shared with the bus personnel ONLY while you '
                  'switch on "I\'m waiting for the bus" inside My Tickets. '
                  'Switch it off and the shared position is deleted from the '
                  'server.\n\nA shared position also disappears from their map '
                  'by itself if your phone stops sending updates for 6 minutes.'
              : 'While a trip is running, this device sends the bus position '
                  'every 15 seconds so passengers can follow it. The broadcast '
                  'stops when you end the trip, and it is stopped automatically '
                  'when you sign out.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _showVersion() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Version & release notes'),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: const [
              Text('Version ${AppInfo.version} (build ${AppInfo.build})',
                  style: TextStyle(fontWeight: FontWeight.w800)),
              SizedBox(height: 10),
              Text('• Live bus map with bus-shaped markers',
                  style: TextStyle(fontSize: 12)),
              Text('• Arrival estimate at your own pickup point',
                  style: TextStyle(fontSize: 12)),
              Text('• Bus personnel can see waiting passengers on the map',
                  style: TextStyle(fontSize: 12)),
              Text('• Seat reservation, boarding and fare summary',
                  style: TextStyle(fontSize: 12)),
              SizedBox(height: 10),
              Text(
                'Buses without a GPS fix are no longer drawn in Puerto Princesa.',
                style: TextStyle(
                    fontSize: 12, color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showAbout() {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('About ${AppInfo.name}'),
        content: const SingleChildScrollView(
          child: Text(
            'A bus tracking and passenger management system for the Puerto '
            'Princesa – southern Palawan highway.\n\n'
            'Passengers see where the bus is, how many seats are left, and an '
            'arrival estimate for their own pickup point. Bus personnel manage '
            'reservations, walk-in passengers and seat count, and can see the '
            'passengers who are waiting for them.\n\n'
            'Distances and arrival times are estimates computed from the '
            'highway route and the last position the bus reported. They are '
            'not a guarantee — always confirm with the bus personnel.',
            style: TextStyle(fontSize: 13, height: 1.4),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final initials = _user.displayName.trim().isEmpty
        ? '?'
        : _user.displayName.trim()[0].toUpperCase();

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        _Header(
          initials: initials,
          name: _user.displayName.isEmpty ? _user.username : _user.displayName,
          roleLabel: _roleLabel,
          roleIcon: _roleIcon,
        ),
        const SizedBox(height: 20),

        // ------------------------------------------------ ACCOUNT
        const _SectionLabel('ACCOUNT'),
        _Card(children: [
          _Tile(
            icon: Icons.badge_outlined,
            title: _user.email ?? '@${_user.username}',
            subtitle: '${_roleLabel} · tap for account details',
            trailing: const Icon(Icons.chevron_right,
                color: AppColors.textMuted, size: 20),
            onTap: _showAccountDetails,
          ),
          if (_user.email != null) ...[
            const Divider(height: 1, color: AppColors.divider),
            _Tile(
              icon: Icons.lock_reset,
              title: 'Change password',
              subtitle: 'Set a new password for this account',
              trailing: const Icon(Icons.chevron_right,
                  color: AppColors.textMuted, size: 20),
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const ChangePasswordScreen()),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 20),

        // ------------------------------------------------ PREFERENCES
        const _SectionLabel('PREFERENCES'),
        _Card(children: [
          _ToggleTile(
            icon: Icons.verified_user_outlined,
            title: 'Stay signed in',
            subtitle: 'Skip the sign-in screen when you reopen the app',
            value: _loaded ? _staySignedIn : true,
            onChanged: _loaded ? _setStaySignedIn : null,
          ),
          const Divider(height: 1, color: AppColors.divider),
          _Tile(
            icon: Icons.my_location,
            title: 'Location sharing',
            subtitle: _user.role == UserRole.passenger
                ? 'Only while "I\'m waiting for the bus" is on'
                : 'Active only while a trip is running',
            trailing: const Icon(Icons.info_outline,
                color: AppColors.textMuted, size: 20),
            onTap: _showLocationInfo,
          ),
        ]),
        const SizedBox(height: 20),

        // ------------------------------------------------ HELP
        const _SectionLabel('HELP'),
        _Card(children: [
          _Tile(
            icon: Icons.menu_book_outlined,
            title: 'How to use ${AppInfo.name}',
            subtitle: 'Short guide for your role',
            trailing: const Icon(Icons.chevron_right,
                color: AppColors.textMuted, size: 20),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => GuideScreen(role: _user.role),
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
          _Tile(
            icon: Icons.build_outlined,
            title: 'Troubleshooting',
            subtitle: 'Map blank, bus not moving, ETA not changing',
            trailing: const Icon(Icons.chevron_right,
                color: AppColors.textMuted, size: 20),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const TroubleshootingScreen()),
            ),
          ),
        ]),
        const SizedBox(height: 20),

        // ------------------------------------------------ ABOUT
        const _SectionLabel('ABOUT'),
        _Card(children: [
          _Tile(
            icon: Icons.info_outline,
            title: 'About ${AppInfo.name}',
            subtitle: AppInfo.tagline,
            trailing: const Icon(Icons.chevron_right,
                color: AppColors.textMuted, size: 20),
            onTap: _showAbout,
          ),
          const Divider(height: 1, color: AppColors.divider),
          _Tile(
            icon: Icons.new_releases_outlined,
            title: 'Version & release notes',
            subtitle: 'v${AppInfo.version}',
            trailing: const Icon(Icons.chevron_right,
                color: AppColors.textMuted, size: 20),
            onTap: _showVersion,
          ),
          const Divider(height: 1, color: AppColors.divider),
          _Tile(
            icon: Icons.privacy_tip_outlined,
            title: 'Privacy policy',
            subtitle: 'What the app stores and who can see it',
            trailing: const Icon(Icons.chevron_right,
                color: AppColors.textMuted, size: 20),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => LegalScreen(user: _user, initialTab: 1),
              ),
            ),
          ),
          const Divider(height: 1, color: AppColors.divider),
          _Tile(
            icon: Icons.description_outlined,
            title: 'Terms and Conditions',
            subtitle: 'Effective ${AppInfo.termsEffective}',
            trailing: const Icon(Icons.chevron_right,
                color: AppColors.textMuted, size: 20),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => LegalScreen(user: _user, initialTab: 0),
              ),
            ),
          ),
        ]),
        const SizedBox(height: 20),

        const Center(
          child: Text(
            '${AppInfo.name} · v${AppInfo.version}',
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
        ),
      ],
    );
  }
}

/// Pushed version of the same screen (used by the admin portal, whose bottom
/// bar already carries five destinations).
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: SettingsTab(user: user),
    );
  }
}

// ======================================================================
//  Building blocks
// ======================================================================
class _Header extends StatelessWidget {
  const _Header({
    required this.initials,
    required this.name,
    required this.roleLabel,
    required this.roleIcon,
  });

  final String initials;
  final String name;
  final String roleLabel;
  final IconData roleIcon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppGradients.primary,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 54,
            height: 54,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.22),
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white.withValues(alpha: 0.5)),
            ),
            alignment: Alignment.center,
            child: Text(
              initials,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  AppInfo.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.85),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: Colors.white.withValues(alpha: 0.45)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(roleIcon, size: 13, color: Colors.white),
                const SizedBox(width: 4),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 96),
                  child: Text(
                    roleLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.3,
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            letterSpacing: 1.2,
            color: AppColors.textMuted,
          ),
        ),
      );
}

class _Card extends StatelessWidget {
  const _Card({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.divider),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.05),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(children: children),
      );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.trailing,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final Widget trailing;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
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
            const SizedBox(width: 12),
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
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            trailing,
          ],
        ),
      ),
    );
  }
}

class _ToggleTile extends StatelessWidget {
  const _ToggleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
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
          const SizedBox(width: 12),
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
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 1),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Switch.adaptive(
            value: value,
            activeThumbColor: AppColors.primary,
            activeTrackColor: AppColors.primary.withValues(alpha: 0.35),
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}
