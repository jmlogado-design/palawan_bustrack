import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  // ---------- Primary blue ----------
  static const Color primary      = Color(0xFF079CE8);
  static const Color primaryDark  = Color(0xFF0679B3);
  static const Color primaryDeep  = Color(0xFF045A85);

  // ---------- Teal / mint accents ----------
  static const Color teal         = Color(0xFF55C6D0);
  static const Color mint         = Color(0xFF8DD9CF);
  static const Color skyBlue      = Color(0xFFB5E1F5);

  // ---------- Light surfaces ----------
  static const Color bgLight      = Color(0xFFEAF4FA);
  static const Color bgLight2     = Color(0xFFD6EAF5);
  // ROUND 23 - SWAPPED. The colour lives in the BACKGROUND now: a dominant,
  // fully saturated blue -> turquoise sheet with no pale fade-out. The light
  // wash that used to BE the background has moved INTO the containers - a card
  // is the old pale background colour (#E4F2FB) at 90%, floating on the strong
  // one. 90% keeps a card clearly lighter than the sheet behind it while still
  // picking up a little of the colour it sits on.
  static const Color surface      = Color(0xE6E4F2FB);

  /// The opaque twin of [surface], for the few places that MUST NOT be see
  /// through: dialogs, bottom sheets, snack bars and the cards that float on
  /// top of the Google map (a map behind the text would fight the text).
  static const Color surfaceSolid = Color(0xFFE4F2FB);
  static const Color surfaceSoft  = Color(0xFFDCEFF9);
  static const Color surfaceLight = Color(0xFFE8F5FC);
  static const Color border       = Color(0xFFBEDFF0);
  static const Color divider      = Color(0xFFD9ECF6);

  // ---------- Text ----------
  // ROUND 23: each text colour now has to clear WCAG AA on the saturated
  // SHEET as well as on the pale cards. These inks do both - measured across
  // all five gradient stops in test/round23_test.dart.
  static const Color textPrimary   = Color(0xFF10222B);
  static const Color textSecondary = Color(0xFF1B3C48);
  static const Color textMuted     = Color(0xFF23434F);

  // ---------- Status colors ----------
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color danger  = Color(0xFFEF4444);
  static const Color info    = Color(0xFF079CE8);

  // ---------- Legacy aliases ----------
  static const Color bgDark   = bgLight;
  static const Color bgDark2  = bgLight2;
  static const Color cardBg   = surface;
  static const Color white    = Color(0xFFFFFFFF);
  static const Color black    = Color(0xFF000000);
}

class AppGradients {
  static const LinearGradient primary = LinearGradient(
    colors: [Color(0xFF079CE8), Color(0xFF55C6D0)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient dark = LinearGradient(
    colors: [Color(0xFF079CE8), Color(0xFF55C6D0), Color(0xFF8DD9CF)],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  /// ROUND 23 - THE BACKGROUND IS THE DESIGN NOW.
  ///
  /// A fully saturated blue -> turquoise -> aqua sheet that runs edge to edge
  /// and NEVER fades out to a pale wash (that wash lives inside the cards now).
  /// Only the first 6% is a darker blue, and that part is hidden behind the app
  /// header - no text is ever printed on it.
  static const LinearGradient body = LinearGradient(
    colors: [
      Color(0xFF0E9BD8),
      Color(0xFF2FBCC8),
      Color(0xFF45C4CE),
      Color(0xFF5FCBD2),
      Color(0xFF7ED6D9),
    ],
    stops: [0.0, 0.06, 0.45, 0.78, 1.0],
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
  );

  /// Two soft light patches laid over [body] for depth - the same organic
  /// lighting the reference design has, without an image asset.
  static const RadialGradient bodyGlow = RadialGradient(
    center: Alignment(-0.9, 0.95),
    radius: 0.9,
    colors: [Color(0x4DFFFFFF), Color(0x00FFFFFF)],
  );
  static const RadialGradient bodyShade = RadialGradient(
    center: Alignment(0.95, -0.7),
    radius: 0.95,
    colors: [Color(0x2E00607A), Color(0x0000607A)],
  );

  static const LinearGradient surface = LinearGradient(
    colors: [Color(0xFFFFFFFF), Color(0xFFF4F9FC)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient success = LinearGradient(
    colors: [Color(0xFF10B981), Color(0xFF059669)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient danger = LinearGradient(
    colors: [Color(0xFFEF4444), Color(0xFFDC2626)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static List<BoxShadow> primaryGlow = [
    BoxShadow(
      color: primary.colors.first.withValues(alpha: 0.35),
      blurRadius: 24,
      spreadRadius: 2,
      offset: const Offset(0, 6),
    ),
  ];
}

class AppText {
  static const String family = 'Inter';

  static const TextStyle h1 = TextStyle(
    fontSize: 32, fontWeight: FontWeight.w800,
    color: AppColors.textPrimary, letterSpacing: -0.5, height: 1.2,
  );
  static const TextStyle h2 = TextStyle(
    fontSize: 24, fontWeight: FontWeight.w800,
    color: AppColors.textPrimary, letterSpacing: -0.3, height: 1.2,
  );
  static const TextStyle h3 = TextStyle(
    fontSize: 18, fontWeight: FontWeight.w700,
    color: AppColors.textPrimary, letterSpacing: -0.2,
  );
  static const TextStyle body = TextStyle(
    fontSize: 14, fontWeight: FontWeight.w500,
    color: AppColors.textPrimary, height: 1.4,
  );
  static const TextStyle bodySmall = TextStyle(
    fontSize: 12, fontWeight: FontWeight.w500,
    color: AppColors.textSecondary, height: 1.4,
  );
  static const TextStyle label = TextStyle(
    fontSize: 11, fontWeight: FontWeight.w700,
    color: AppColors.textMuted, letterSpacing: 0.8,
  );
  static const TextStyle statValue = TextStyle(
    fontSize: 28, fontWeight: FontWeight.w800,
    color: AppColors.textPrimary, letterSpacing: -0.5,
  );
}

class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;

  static const double radiusSm = 14;
  static const double radiusMd = 20;
  static const double radiusLg = 26;
  static const double radiusXl = 34;
}

const double kBaseFare = 20.0;
const double kDiscountRate = 0.20;
const int kMaxStrikes = 3;
const int kDefaultCapacity = 30;

final ThemeData appTheme = ThemeData(
  useMaterial3: true,
  brightness: Brightness.light,
  scaffoldBackgroundColor: AppColors.bgLight,
  fontFamily: AppText.family,
  colorScheme: const ColorScheme.light(
    primary: AppColors.primary,
    secondary: AppColors.teal,
    surface: AppColors.surfaceSolid,
    error: AppColors.danger,
    onPrimary: Colors.white,
    onSecondary: Colors.white,
    onSurface: AppColors.textPrimary,
    onError: Colors.white,
    outline: AppColors.border,
  ),
  appBarTheme: const AppBarTheme(
    backgroundColor: AppColors.primary,
    foregroundColor: Colors.white,
    elevation: 0,
    centerTitle: false,
    systemOverlayStyle: SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      statusBarBrightness: Brightness.dark,
    ),
    titleTextStyle: TextStyle(
      fontSize: 20, fontWeight: FontWeight.w800,
      color: Colors.white, letterSpacing: -0.3,
    ),
    iconTheme: IconThemeData(color: Colors.white),
  ),
  textTheme: const TextTheme(
    displayLarge: AppText.h1,
    displayMedium: AppText.h2,
    titleLarge: AppText.h3,
    bodyLarge: AppText.body,
    bodyMedium: AppText.body,
    bodySmall: AppText.bodySmall,
    labelLarge: AppText.label,
    labelSmall: AppText.label,
  ),
  inputDecorationTheme: InputDecorationTheme(
    filled: true,
    fillColor: AppColors.surfaceLight,
    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
    hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 14),
    labelStyle: const TextStyle(color: AppColors.textSecondary, fontSize: 14),
    prefixIconColor: AppColors.textSecondary,
    suffixIconColor: AppColors.textSecondary,
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      borderSide: const BorderSide(color: AppColors.border, width: 1),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      borderSide: const BorderSide(color: AppColors.border, width: 1),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      borderSide: const BorderSide(color: AppColors.danger, width: 1),
    ),
  ),
  elevatedButtonTheme: ElevatedButtonThemeData(
    style: ElevatedButton.styleFrom(
      backgroundColor: AppColors.primary,
      foregroundColor: Colors.white,
      disabledBackgroundColor: AppColors.surfaceLight,
      disabledForegroundColor: AppColors.textMuted,
      elevation: 0,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, letterSpacing: 0.2),
    ),
  ),
  outlinedButtonTheme: OutlinedButtonThemeData(
    style: OutlinedButton.styleFrom(
      foregroundColor: AppColors.primary,
      side: const BorderSide(color: AppColors.primary, width: 1.4),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
      ),
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
    ),
  ),
  textButtonTheme: TextButtonThemeData(
    style: TextButton.styleFrom(
      foregroundColor: AppColors.primary,
      textStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
    ),
  ),
  floatingActionButtonTheme: const FloatingActionButtonThemeData(
    backgroundColor: AppColors.primary,
    foregroundColor: Colors.white,
    elevation: 6,
  ),
  cardTheme: CardThemeData(
    color: AppColors.surface,
    elevation: 0,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusLg),
      side: BorderSide(color: AppColors.border.withValues(alpha: 0.85), width: 1),
    ),
    margin: EdgeInsets.zero,
  ),
  dialogTheme: DialogThemeData(
    backgroundColor: AppColors.surfaceSolid,
    surfaceTintColor: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppSpacing.radiusXl),
    ),
    titleTextStyle: AppText.h3,
    contentTextStyle: AppText.body,
  ),
  bottomSheetTheme: const BottomSheetThemeData(
    backgroundColor: AppColors.surfaceSolid,
    surfaceTintColor: Colors.transparent,
    modalBackgroundColor: AppColors.surfaceSolid,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(32)),
    ),
  ),
  navigationBarTheme: NavigationBarThemeData(
    backgroundColor: AppColors.surface,
    indicatorColor: AppColors.primary.withValues(alpha: 0.15),
    elevation: 0,
    height: 68,
    labelTextStyle: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) {
        return const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: AppColors.primary);
      }
      return const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.textMuted);
    }),
    iconTheme: WidgetStateProperty.resolveWith((states) {
      if (states.contains(WidgetState.selected)) {
        return const IconThemeData(color: AppColors.primary, size: 22);
      }
      return const IconThemeData(color: AppColors.textMuted, size: 22);
    }),
  ),
  dividerTheme: const DividerThemeData(color: AppColors.divider, thickness: 1, space: 1),
  snackBarTheme: SnackBarThemeData(
    backgroundColor: AppColors.surfaceSolid,
    contentTextStyle: const TextStyle(color: AppColors.textPrimary, fontSize: 14, fontWeight: FontWeight.w600),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppSpacing.radiusMd)),
    behavior: SnackBarBehavior.floating,
  ),
  progressIndicatorTheme: const ProgressIndicatorThemeData(
    color: AppColors.primary,
    linearTrackColor: AppColors.surfaceLight,
    circularTrackColor: AppColors.surfaceLight,
  ),
  chipTheme: ChipThemeData(
    backgroundColor: AppColors.surface,
    selectedColor: AppColors.primary,
    disabledColor: AppColors.surfaceLight,
    labelStyle: const TextStyle(color: AppColors.textPrimary, fontSize: 12, fontWeight: FontWeight.w600),
    secondaryLabelStyle: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(20),
      side: const BorderSide(color: AppColors.border),
    ),
    side: const BorderSide(color: AppColors.border),
  ),
  iconTheme: const IconThemeData(color: AppColors.textPrimary, size: 22),
  scrollbarTheme: ScrollbarThemeData(
    thumbColor: WidgetStateProperty.all(AppColors.primary.withValues(alpha: 0.5)),
    radius: const Radius.circular(10),
    thickness: WidgetStateProperty.all(4),
  ),
);