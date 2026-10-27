// lib/widgets/app_logo.dart — NEW FILE (round 13)
//
// The login screen used to draw a generic Material bus icon inside a gradient
// circle, which does not look like the app people tap on their home screen.
//
// This widget shows the SAME artwork the launcher icon is built from:
//
//   assets/images/logo.png
//
// That file is already declared in pubspec.yaml (it is what flutter_launcher_icons
// and flutter_native_splash consume), so nothing has to be added to the project.
//
// If the asset is ever missing, the widget falls back to the old circle + icon
// instead of showing a broken-image box - the login screen must always render.
import 'package:flutter/material.dart';

import '../utils/constants.dart';
import '../assets/bus_icon_png.dart';

class AppLogo extends StatelessWidget {
  const AppLogo({
    super.key,
    this.size = 76,
    this.assetPath = kAppLogoAsset,
    this.fallbackToOldCircle = true,
  });

  final double size;

  /// Exposed so a test can point at a missing file and prove the fallback.
  final String assetPath;

  /// The pre-round-13 look, used only when the asset cannot be loaded.
  final bool fallbackToOldCircle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Image.asset(
        assetPath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        filterQuality: FilterQuality.high,
        // A missing/corrupt logo must never break the login screen.
        errorBuilder: (context, error, stack) =>
            fallbackToOldCircle ? _OldLogo(size: size) : const SizedBox.shrink(),
      ),
    );
  }
}

/// The application icon file, as wired in pubspec.yaml.
const String kAppLogoAsset = 'assets/images/logo.png';

class _OldLogo extends StatelessWidget {
  const _OldLogo({required this.size});
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: const BoxDecoration(
        gradient: AppGradients.primary,
        shape: BoxShape.circle,
      ),
      alignment: Alignment.center,
      // Same embedded bus picture the map markers use: no asset lookup, so this
      // fallback can never fail a second time.
      child: Padding(
        padding: EdgeInsets.all(size * 0.22),
        child: Image.memory(
          kBusIconBytes,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => Icon(
            Icons.directions_bus_filled,
            size: size * 0.55,
            color: Colors.white,
          ),
        ),
      ),
    );
  }
}
