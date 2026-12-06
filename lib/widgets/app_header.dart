// lib/widgets/app_header.dart — NEW FILE (round 12)
//
// The app header is its own widget now, separate from the screens and from the
// bottom navigation bar (see lib/screens/app_shell.dart):
//
//   [ header  ..................................  (profile) ]
//   [ screen content .....................................  ]
//   [ bottom navigation bar ..............................  ]
//
// The header shows ONLY the portal title and the signed-in account's picture —
// no name, no logout icon (both moved to the Profile screen, which opens when
// the picture is tapped).
//
// The picture comes from the Google account: Firebase stores it on the signed-in
// user (User.photoURL) and keeps it across app restarts. If the account has no
// picture (email sign-in, or Google returned none) an initials circle is drawn
// instead, so the header never shows a broken image.
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../models/user_model.dart';
import '../screens/profile_screen.dart';
import '../utils/constants.dart';

/// The photo URL of the account that is signed in right now, if any.
///
/// Wrapped in try/catch: on a cold start Firebase may not be initialised yet,
/// and a signed-out device has no currentUser. Both simply mean "no photo".
String? signedInPhotoUrl() {
  try {
    final url = FirebaseAuth.instance.currentUser?.photoURL;
    if (url == null) return null;
    return url.trim().isEmpty ? null : url.trim();
  } catch (_) {
    return null;
  }
}

class AppHeader extends StatelessWidget implements PreferredSizeWidget {
  const AppHeader({
    super.key,
    required this.title,
    required this.user,
    this.photoUrl,
  });

  final String title;
  final AppUser user;

  /// Test / preview override. The app leaves it null and reads Firebase Auth.
  final String? photoUrl;

  @override
  // ROUND 21: the header used to be kToolbarHeight + 8 (64 px) tall with 8 px of
  // padding on both sides, which left an empty strip above and below the title.
  // It is now a slim 56 px ribbon - still comfortable to tap, no dead space.
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return Container(
      // ROUND 21: the header is a light card in the same blue/teal family as
      // the login screen, rounded at the bottom and lifted by a soft shadow.
      // A rounded edge + shadow replaces the old hard 1px divider line.
      decoration: BoxDecoration(
        // 88% opaque: the blue/teal of the body gradient glows softly through
        // the header, the same way the login card floats on that gradient.
        color: AppColors.surface.withValues(alpha: 0.88),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeep.withValues(alpha: 0.10),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 12, 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
              ProfileAvatarButton(
                user: user,
                photoUrl: photoUrl,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The round picture in the header. Tap = open the Profile screen.
class ProfileAvatarButton extends StatelessWidget {
  const ProfileAvatarButton({
    super.key,
    required this.user,
    this.photoUrl,
    this.size = 40,
  });

  final AppUser user;
  final String? photoUrl;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Profile',
      child: Tooltip(
        message: 'Profile',
        child: InkWell(
          borderRadius: BorderRadius.circular(size),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ProfileScreen(user: user)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(2),
            child: ProfileAvatar(
              user: user,
              photoUrl: photoUrl,
              size: size,
            ),
          ),
        ),
      ),
    );
  }
}

/// Just the circle: Google photo when there is one, initials otherwise.
class ProfileAvatar extends StatelessWidget {
  const ProfileAvatar({
    super.key,
    required this.user,
    this.photoUrl,
    this.size = 40,
  });

  final AppUser user;
  final String? photoUrl;
  final double size;

  static String initialsOf(AppUser user) {
    final name = user.displayName.trim().isEmpty
        ? user.username.trim()
        : user.displayName.trim();
    if (name.isEmpty) return '?';
    final parts = name.split(RegExp(r'\s+'));
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return (parts.first[0] + parts.last[0]).toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final url = photoUrl ?? signedInPhotoUrl();
    final initials = initialsOf(user);

    Widget fallback() => Container(
          width: size,
          height: size,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            gradient: AppGradients.primary,
            shape: BoxShape.circle,
          ),
          child: Text(
            initials,
            style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.38,
              fontWeight: FontWeight.w800,
            ),
          ),
        );

    final child = url == null
        ? fallback()
        : ClipOval(
            child: Image.network(
              url,
              width: size,
              height: size,
              fit: BoxFit.cover,
              // A dead URL (offline, revoked photo) must never show a broken
              // icon in the header - fall back to the initials circle.
              errorBuilder: (_, __, ___) => fallback(),
              loadingBuilder: (context, widget, progress) =>
                  progress == null ? widget : fallback(),
            ),
          );

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: child,
    );
  }
}
