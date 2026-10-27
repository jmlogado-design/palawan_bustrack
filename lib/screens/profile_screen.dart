// lib/screens/profile_screen.dart — NEW FILE (round 12)
//
// Opened by tapping the picture in the app header.
//
// This is where the account lives now: your Google picture, who you are, the
// way into Settings, and SIGN OUT (the header no longer carries a logout icon).
import 'package:flutter/material.dart';

import '../models/user_model.dart';
import '../services/auth_service.dart';
import '../utils/constants.dart';
import '../widgets/app_header.dart';
import '../widgets/confirm_dialog.dart';
import 'change_password_screen.dart';
import 'settings/settings_tab.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key, required this.user, this.photoUrl});

  final AppUser user;

  /// Test / preview override. The app leaves it null (Firebase Auth photo).
  final String? photoUrl;

  String get _roleLabel => switch (user.role) {
        UserRole.passenger => 'Passenger',
        UserRole.driver => 'Bus Personnel',
        UserRole.admin => 'Administrator',
      };

  IconData get _roleIcon => switch (user.role) {
        UserRole.passenger => Icons.person_outline,
        UserRole.driver => Icons.directions_bus_outlined,
        UserRole.admin => Icons.admin_panel_settings_outlined,
      };

  Future<void> _signOut(BuildContext context) async {
    final ok = await showConfirmDialog(
      context,
      title: 'Sign out?',
      message: 'You will need to sign in again to see your bookings and buses.',
      confirmLabel: 'Sign out',
      confirmColor: AppColors.danger,
      icon: Icons.logout,
    );
    if (!ok || !context.mounted) return;

    await AuthService().signOut();
    if (!context.mounted) return;
    Navigator.of(context).pushNamedAndRemoveUntil('/', (r) => false);
  }

  void _showDetails(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Account details'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _row('Name', user.displayName.isEmpty ? user.username : user.displayName),
            _row('Username', '@${user.username}'),
            if (user.email != null) _row('Email', user.email!),
            _row('Role', _roleLabel),
            if (user.role == UserRole.passenger) _row('Strikes', '${user.strikes}'),
            _row('User ID', user.uid),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  static Widget _row(String label, String value) => Padding(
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
        children: [
          // ---------- the Google picture, big ----------
          Center(
            child: ProfileAvatar(user: user, photoUrl: photoUrl, size: 96),
          ),
          const SizedBox(height: 14),
          Text(
            user.displayName.isEmpty ? user.username : user.displayName,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
          if (user.email != null) ...[
            const SizedBox(height: 2),
            Text(
              user.email!,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
          const SizedBox(height: 10),
          Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: AppColors.primary.withValues(alpha: 0.35)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(_roleIcon, size: 13, color: AppColors.primary),
                  const SizedBox(width: 5),
                  Text(
                    _roleLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // ---------- account shortcuts ----------
          _Card(children: [
            _Tile(
              icon: Icons.badge_outlined,
              title: 'Account details',
              subtitle: 'Name, username, role and user ID',
              onTap: () => _showDetails(context),
            ),
            if (user.email != null) ...[
              const Divider(height: 1, color: AppColors.divider),
              _Tile(
                icon: Icons.lock_reset,
                title: 'Change password',
                subtitle: 'Set a new password for this account',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
                ),
              ),
            ],
            const Divider(height: 1, color: AppColors.divider),
            _Tile(
              icon: Icons.settings_outlined,
              title: 'Settings',
              subtitle: 'Stay signed in, help, terms and privacy',
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => SettingsScreen(user: user)),
              ),
            ),
          ]),
          const SizedBox(height: 24),

          // ---------- sign out ----------
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: () => _signOut(context),
              icon: const Icon(Icons.logout, size: 18),
              label: const Text('Sign out'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.danger,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ),
          const SizedBox(height: 10),
          const Text(
            'Signing out also stops sharing your location and removes any '
            'position this account shared with a bus crew.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          const SizedBox(height: 20),
          const Center(
            child: Text(
              '${AppInfo.name} · v${AppInfo.version}',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }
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
        ),
        child: Column(children: children),
      );
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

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
                        fontSize: 11, color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(Icons.chevron_right, color: AppColors.textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}
