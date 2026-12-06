// lib/screens/login_screen.dart  —  FULL REPLACEMENT FILE (same path, same name)
//
// This file is SELF-CONTAINED on purpose. It does not import google_logo.dart
// and it does not depend on any particular version of AuthService, so copying
// it over your file cannot break on a missing import or a changed method.
//
// It gives you:
//   * "Stay signed in" checkbox + automatic sign-in on the next launch
//   * last email prefilled
//   * Sign in with Google — the REAL four-colour Google "G", drawn with vector
//     paths (no SVG, no network image, no asset file, nothing to configure)
//   * email/password sign-in with friendly error messages
//
// Requires in pubspec.yaml:  google_sign_in  (Google Sign-In 7.x API)
//   flutter pub add google_sign_in
//
// On web, the Google client ID is read from:
//   --dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com
// or from <meta name="google-signin-client_id" content="xxxx"> in web/index.html
// On Android nothing is needed in code: it comes from google-services.json.
//
// ---------------------------------------------------------------------------
// ROUND 27 - THE DESKTOP BUILD IS THE ADMIN CONSOLE
// ---------------------------------------------------------------------------
// "flutter build web" produces the desktop build, and on that build:
//   * ONLY admin accounts may sign in. A passenger or crew account is signed
//     back out immediately, with a message saying which app to use instead
//     (DesktopMode, lib/utils/desktop_mode.dart).
//   * An email with no users/{uid} document is refused BEFORE a passenger
//     profile could be created - the console never invents accounts.
//   * The Google button and "Create New Account" are hidden: those two exist to
//     make passenger accounts, and a web OAuth client is not part of this build.
//   * The card shows an "ADMIN MONITORING CONSOLE" badge so nobody mistakes the
//     desktop window for the phone app.
// The Android build is completely unaffected: every branch below is behind
// DesktopMode.isDesktopBuild (which is kIsWeb).

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;
import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_model.dart';
import '../utils/constants.dart';
import '../utils/desktop_mode.dart';
import '../widgets/app_logo.dart';
import '../widgets/loading_button.dart';
import '../widgets/toast_helper.dart';
import 'admin/admin_home.dart';
import 'change_password_screen.dart';
import 'driver/driver_home.dart';
import 'passenger/passenger_home.dart';
import 'register_screen.dart';
import 'settings/legal_screen.dart';
import 'terms_gate_screen.dart';
import 'verify_email_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  /// Test hook: forget the memoised Google SDK initialisation.
  @visibleForTesting
  static void debugResetGoogleInit() => _LoginScreenState._googleInit = null;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // ---- preference keys (kept identical to AuthService's, so a session saved
  // ---- by the other code path is still recognised)
  static const String _kStay = 'auth.staySignedIn';
  static const String _kEmail = 'auth.lastEmail';

  /// Web only: supply the OAuth *web* client ID.
  static const String _webClientId =
      String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  final _email = TextEditingController();
  final _password = TextEditingController();

  bool _loading = false;
  bool _googleLoading = false;
  bool _showPwd = false;
  bool _staySignedIn = true;
  bool _checkingSession = true;

  bool get _isBusy => _loading || _googleLoading;

  @override
  void initState() {
    super.initState();
    // Warm up the Google SDK WITHOUT awaiting: a slow SDK must never hold up
    // the form. On web the picker is a popup, and browsers block popups that
    // open after an await, so the SDK has to be ready before the tap.
    _initGoogleSdk();
    _bootstrap();
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  // =====================================================================
  // STARTUP: restore the checkbox, the email, and any saved session
  // =====================================================================
  Future<void> _bootstrap() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final remember = prefs.getBool(_kStay) ?? true;
      final lastEmail = prefs.getString(_kEmail) ?? '';

      if (!mounted) return;
      setState(() {
        _staySignedIn = remember;
        if (lastEmail.isNotEmpty) _email.text = lastEmail;
      });

      final user = FirebaseAuth.instance.currentUser;

      // Not remembered: make sure no session survives into the next launch.
      if (!remember) {
        if (user != null) {
          try {
            await FirebaseAuth.instance.signOut();
          } catch (_) {}
        }
        if (mounted) setState(() => _checkingSession = false);
        return;
      }

      if (user != null) {
        final restored = await _restoreSession(user);
        if (!mounted) return;
        if (restored) return; // navigated away
      }
    } catch (_) {
      // Any problem: fall through to showing the form.
    }

    if (mounted) setState(() => _checkingSession = false);
  }

  /// Returns true if it navigated somewhere.
  Future<bool> _restoreSession(User user) async {
    try {
      await user.reload();
    } catch (_) {
      // Offline: continue with the cached state.
    }

    final current = FirebaseAuth.instance.currentUser;
    if (current == null) return false;

    // Email accounts must be verified; phone accounts have no email.
    final isPhoneUser = current.phoneNumber != null;
    if (!isPhoneUser && !current.emailVerified) {
      if (!mounted) return true;
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const VerifyEmailScreen()),
      );
      return true;
    }

    final profile = await _fetchProfile(current.uid);
    if (profile == null) {
      try {
        await FirebaseAuth.instance.signOut();
      } catch (_) {}
      return false;
    }

    if (!mounted) return true;
    _routeToHome(profile);
    return true;
  }

  // =====================================================================
  // PROFILE (users/{uid})
  // =====================================================================
  Future<AppUser?> _fetchProfile(String uid) async {
    final doc =
        await FirebaseFirestore.instance.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    final data = doc.data();
    if (data == null) return null;
    return AppUser.fromMap(data);
  }

  Future<AppUser> _createProfile({
    required User user,
    String? fallbackName,
  }) async {
    final email = user.email ?? '';
    final name = (user.displayName ?? fallbackName ?? '').trim();
    final profile = AppUser(
      uid: user.uid,
      username: email.contains('@')
          ? email.split('@').first
          : 'user_${user.uid.length > 6 ? user.uid.substring(0, 6) : user.uid}',
      displayName: name.isEmpty ? 'Passenger' : name,
      role: UserRole.passenger,
      email: email.isEmpty ? null : email,
    );
    await FirebaseFirestore.instance
        .collection('users')
        .doc(profile.uid)
        .set(profile.toMap());
    return profile;
  }

  // =====================================================================
  // EMAIL + PASSWORD
  // =====================================================================
  Future<void> _login() async {
    final email = _email.text.trim();
    final pwd = _password.text;

    if (email.isEmpty || pwd.isEmpty) {
      ToastHelper.show(context, 'Please enter your email and password',
          type: ToastType.error);
      return;
    }
    if (!email.contains('@')) {
      ToastHelper.show(context, 'Please enter a valid email address',
          type: ToastType.error);
      return;
    }

    setState(() => _loading = true);
    try {
      final cred = await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: pwd,
      );
      final user = cred.user;
      if (user == null) throw Exception('Sign-in returned no user.');

      // Credentials are valid: the checkbox choice is now a real decision, so
      // save it BEFORE the verification detour below can return early.
      await _saveChoice(email);

      try {
        await user.reload();
      } catch (_) {}

      final current = FirebaseAuth.instance.currentUser;
      final verified = current?.emailVerified ?? false;
      if (!verified && current?.phoneNumber == null) {
        try {
          await current?.sendEmailVerification();
        } catch (_) {}
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const VerifyEmailScreen()),
        );
        return;
      }

      final existing = await _fetchProfile(user.uid);

      // ROUND 27: on the desktop build an unknown email must NOT get a
      // passenger profile written for it - refuse before anything is created.
      if (existing == null &&
          DesktopMode.isDesktopBuild &&
          DesktopMode.adminConsole) {
        await _denyDesktop(
          UserRole.passenger,
          message: DesktopMode.noProfileMessage,
        );
        return;
      }

      final profile =
          existing ?? await _createProfile(user: user, fallbackName: email);

      if (!mounted) return;
      _routeToHome(profile);
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      ToastHelper.show(context, _authMessage(e), type: ToastType.error);
    } catch (_) {
      if (!mounted) return;
      ToastHelper.show(context, 'Something went wrong. Please try again.',
          type: ToastType.error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _authMessage(FirebaseAuthException e) => switch (e.code) {
        'user-not-found' => 'No account found with that email',
        'wrong-password' => 'Incorrect password',
        'invalid-credential' => 'Email or password is incorrect',
        'invalid-email' => 'That email address is not valid',
        'user-disabled' => 'This account has been disabled',
        'too-many-requests' => 'Too many attempts. Try again later.',
        'network-request-failed' => 'No internet connection. Check your network.',
        'email-already-in-use' => 'That email is already registered',
        'weak-password' => 'Please use a stronger password',
        _ => e.message ?? 'Sign-in failed',
      };

  Future<void> _saveChoice(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kStay, _staySignedIn);
    await prefs.setString(_kEmail, email.trim());
  }

  // =====================================================================
  // GOOGLE SIGN-IN
  // =====================================================================
  static Future<void>? _googleInit;

  /// Initialises google_sign_in once. Memoised + race-safe: the warm-up and the
  /// button can both call it, and the SDK allows initialize() exactly once.
  static Future<void> _initGoogleSdk() {
    return _googleInit ??= () async {
      try {
        if (kIsWeb) {
          // Web REQUIRES a client id. Empty string => null => falls back to the
          // <meta name="google-signin-client_id"> tag in web/index.html.
          await GoogleSignIn.instance.initialize(
            clientId: _webClientId.isEmpty ? null : _webClientId,
          );
        } else {
          // Android/iOS take the identifiers from google-services.json.
          await GoogleSignIn.instance.initialize();
        }
      } on StateError {
        // Already initialised elsewhere (hot restart, another screen).
      }
    }()
        .timeout(
          const Duration(seconds: 10),
          onTimeout: () {
            _googleInit = null; // let the next tap retry
            throw const GoogleSignInException(
              code: GoogleSignInExceptionCode.providerConfigurationError,
              description:
                  'Google Sign-In did not start. Check your internet connection, then try again.',
            );
          },
        )
        .catchError((Object e) {
          _googleInit = null;
          throw e;
        });
  }

  Future<void> _signInWithGoogle() async {
    if (_isBusy) return;
    setState(() => _googleLoading = true);

    try {
      await _initGoogleSdk();

      // 7.x: returns a non-nullable account and THROWS when the user cancels.
      final account = await GoogleSignIn.instance.authenticate();

      final idToken = account.authentication.idToken;
      if (idToken == null || idToken.isEmpty) {
        throw const GoogleSignInException(
          code: GoogleSignInExceptionCode.providerConfigurationError,
          description:
              'Google returned no ID token. google-services.json needs a web '
              'OAuth client (client_type 3).',
        );
      }

      final cred = await FirebaseAuth.instance.signInWithCredential(
        GoogleAuthProvider.credential(idToken: idToken),
      );
      final user = cred.user;
      if (user == null) throw Exception('Firebase returned no user.');

      var profile = await _fetchProfile(user.uid);
      profile ??= await _createProfile(user: user);

      await _saveChoice(user.email ?? account.email);

      if (!mounted) return;
      // Round-11: tell the user the Google sign-in actually worked.
      // Shown BEFORE navigating: the ScaffoldMessenger lives above the
      // Navigator (it is created by MaterialApp), so the snackbar survives the
      // login route being replaced and is still on screen once the home screen
      // appears.
      ToastHelper.show(
        context,
        'Successfully signed in',
        type: ToastType.success,
      );
      _routeToHome(profile);
    } catch (e) {
      final msg = _googleMessage(e);
      if (msg != null && mounted) {
        ToastHelper.show(context, msg, type: ToastType.error);
      }
    } finally {
      if (mounted) setState(() => _googleLoading = false);
    }
  }

  /// Turns a Google failure into something worth showing. `null` = say nothing
  /// (the user simply closed the account picker).
  String? _googleMessage(Object error) {
    if (error is GoogleSignInException) {
      switch (error.code) {
        case GoogleSignInExceptionCode.canceled:
          return null;
        case GoogleSignInExceptionCode.clientConfigurationError:
          return 'Google Sign-In is not set up for this build. Add this '
              "build's SHA-1 in Firebase, re-download google-services.json, "
              'then flutter clean.';
        case GoogleSignInExceptionCode.providerConfigurationError:
          return error.description ??
              'Google Sign-In is misconfigured. Enable the Google provider in '
                  'Firebase and re-download google-services.json.';
        case GoogleSignInExceptionCode.uiUnavailable:
          return 'Google Sign-In could not open. Close other sign-in prompts '
              'and try again.';
        case GoogleSignInExceptionCode.interrupted:
          return 'Google Sign-In was interrupted. Please try again.';
        case GoogleSignInExceptionCode.userMismatch:
          return 'That Google account does not match the one already signed in.';
        case GoogleSignInExceptionCode.unknownError:
          return error.description ?? 'Google Sign-In failed. Please try again.';
      }
    }

    final text = error.toString();
    if (text.contains('ClientID not set')) {
      return 'Web sign-in needs a client ID: add '
          '<meta name="google-signin-client_id" content="..."> to '
          'web/index.html, or run with '
          '--dart-define=GOOGLE_WEB_CLIENT_ID=...';
    }
    if (text.contains('serverClientId must be provided')) {
      return 'google-services.json has no web OAuth client (client_type 3). '
          'Enable Google in Firebase and download the file again.';
    }
    if (text.contains('ApiException: 10') ||
        text.contains('DEVELOPER_ERROR') ||
        text.contains('28444')) {
      return 'Google Sign-In rejected this build (code 10). The SHA-1 of this '
          'signing key is not registered for the app in Firebase.';
    }
    if (text.contains('network')) {
      return 'No internet connection. Check your network and try again.';
    }
    return 'Google Sign-In failed: $text';
  }

  // =====================================================================
  // NAVIGATION
  // =====================================================================
  Widget _homeFor(AppUser user) => switch (user.role) {
        UserRole.admin => AdminHome(user: user),
        UserRole.driver => DriverHome(user: user),
        UserRole.passenger => PassengerHome(user: user),
      };

  /// ROUND 27: sign a non-admin account straight back out of the desktop build
  /// and explain which app it should be using. Also used when the email has no
  /// admin profile at all.
  Future<void> _denyDesktop(UserRole role, {String? message}) async {
    try {
      await FirebaseAuth.instance.signOut();
    } catch (_) {
      // Already signed out - nothing to undo.
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _googleLoading = false;
      _checkingSession = false;
    });
    ToastHelper.show(
      context,
      message ?? DesktopMode.deniedMessage(role),
      type: ToastType.error,
    );
  }

  /// ROUND-16: "agree on terms and conditions on login and apply the privacy".
  ///
  /// The portal is only opened once this ACCOUNT has accepted the terms and the
  /// privacy policy. Acceptance is stored per account (see legal_screen.dart), so
  /// on the shared phone each of the six staff accounts agrees once, and a
  /// returning account goes straight in.
  Future<void> _routeToHome(AppUser user) async {
    // ROUND 27: the desktop (web) build is the admin monitoring console only.
    if (!DesktopMode.allowsRole(user.role)) {
      await _denyDesktop(user.role);
      return;
    }

    bool accepted = false;
    try {
      accepted = await termsAcceptedFor(user.uid);
    } catch (_) {
      accepted = false;
    }
    if (!mounted) return;

    if (accepted) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => _homeFor(user)),
      );
      return;
    }

    Navigator.of(context).pushReplacement(
      MaterialPageRoute(
        builder: (_) => TermsGateScreen(
          user: user,
          continueTo: (_) => _homeFor(user),
        ),
      ),
    );
  }

  // =====================================================================
  // UI
  // =====================================================================
  @override
  Widget build(BuildContext context) {
    // While the saved session is checked, show a spinner instead of flashing
    // the form and then jumping away from it.
    if (_checkingSession) {
      return Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: AppGradients.dark),
          child: const Center(
            child: SizedBox(
              width: 34,
              height: 34,
              child: CircularProgressIndicator(
                strokeWidth: 2.6,
                color: Colors.white,
              ),
            ),
          ),
        ),
      );
    }

    final isBusy = _isBusy;

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: AppGradients.dark),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Container(
                constraints: const BoxConstraints(maxWidth: 420),
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(28),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.15),
                      blurRadius: 30,
                      offset: const Offset(0, 15),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Round 13: the logo is the SAME picture as the app icon
                    // (assets/images/logo.png - the file the launcher icon and
                    // the splash screen are generated from), not a generic
                    // Material bus glyph.
                    const AppLogo(size: 84),
                    const SizedBox(height: 16),
                    ShaderMask(
                      shaderCallback: (rect) =>
                          AppGradients.primary.createShader(rect),
                      child: const Text(
                        'Palawan BusTrack',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Premium Smart Transit System',
                      style: TextStyle(
                        color: AppColors.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    // ROUND 27: make it impossible to mistake the desktop
                    // console for the phone app.
                    if (DesktopMode.isDesktopBuild) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceSoft,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.desktop_windows_outlined,
                                size: 15, color: AppColors.textSecondary),
                            SizedBox(width: 6),
                            Text(
                              'ADMIN MONITORING CONSOLE',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.6,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 28),

                    // ---------- Email ----------
                    TextField(
                      controller: _email,
                      keyboardType: TextInputType.emailAddress,
                      autocorrect: false,
                      enabled: !isBusy,
                      decoration: const InputDecoration(
                        labelText: 'Email',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // ---------- Password ----------
                    TextField(
                      controller: _password,
                      obscureText: !_showPwd,
                      enabled: !isBusy,
                      onSubmitted: (_) => _login(),
                      decoration: InputDecoration(
                        labelText: 'Password',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(_showPwd
                              ? Icons.visibility_off
                              : Icons.visibility),
                          onPressed: () =>
                              setState(() => _showPwd = !_showPwd),
                        ),
                      ),
                    ),

                    // ---------- Stay signed in ----------
                    const SizedBox(height: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: isBusy
                          ? null
                          : () => setState(
                              () => _staySignedIn = !_staySignedIn),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 26,
                              height: 26,
                              child: Checkbox(
                                value: _staySignedIn,
                                activeColor: AppColors.primary,
                                side: const BorderSide(
                                    color: AppColors.border, width: 1.6),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                onChanged: isBusy
                                    ? null
                                    : (v) => setState(
                                        () => _staySignedIn = v ?? false),
                              ),
                            ),
                            const SizedBox(width: 10),
                            const Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Stay signed in',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  Text(
                                    'Sign me in automatically next time',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Icon(
                              Icons.lock_person_outlined,
                              size: 18,
                              color: _staySignedIn
                                  ? AppColors.primary
                                  : AppColors.textMuted,
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 14),

                    // ---------- Sign In ----------
                    LoadingButton(
                      label: 'Sign In',
                      icon: Icons.arrow_forward,
                      loading: _loading,
                      onPressed: isBusy ? null : _login,
                    ),
                    const SizedBox(height: 16),

                    if (!DesktopMode.isDesktopBuild) ...[
                    Row(
                      children: [
                        const Expanded(child: Divider(color: AppColors.divider)),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Text(
                            'OR',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.textSecondary,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Expanded(child: Divider(color: AppColors.divider)),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // ---------- Sign in with Google ----------
                    // White button + the REAL four-colour Google mark, painted
                    // with vector paths. The old version used
                    // Image.network('....svg'), which Flutter cannot decode, so
                    // it always fell back to a grey icon.
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: OutlinedButton(
                        onPressed: isBusy ? null : _signInWithGoogle,
                        style: OutlinedButton.styleFrom(
                          backgroundColor: Colors.white,
                          foregroundColor: AppColors.textPrimary,
                          side: BorderSide(
                            color:
                                isBusy ? AppColors.divider : AppColors.border,
                            width: 1.4,
                          ),
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            if (_googleLoading)
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            else
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child: CustomPaint(
                                  painter: _GoogleMarkPainter(),
                                ),
                              ),
                            const SizedBox(width: 12),
                            Flexible(
                              child: Text(
                                _googleLoading
                                    ? 'Signing in...'
                                    : 'Sign in with Google',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                  color: isBusy
                                      ? AppColors.textMuted
                                      : AppColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    ],

                    const SizedBox(height: 4),
                    // Phone-number sign-in was removed on request. Email/password
                    // and Google are the only ways in.

                    // ROUND 27: no self-registration on the admin console.
                    if (!DesktopMode.isDesktopBuild)
                      TextButton(
                        onPressed: isBusy
                            ? null
                            : () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => const RegisterScreen(),
                                  ),
                                ),
                        child: const Text('Create New Account'),
                      ),
                    TextButton(
                      onPressed: isBusy
                          ? null
                          : () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      const ChangePasswordScreen(),
                                ),
                              ),
                      child: const Text('Change Password'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// =========================================================================
// The Google "G", as four filled vector paths.
//
// Geometry is Google's official 24x24 brand mark, converted 1:1 into Flutter
// Path commands, so it renders in full colour at any size with no image, no
// SVG decoder, no asset and no network call.
// =========================================================================
class _GoogleMarkPainter extends CustomPainter {
  const _GoogleMarkPainter();

  static const Color _blue = Color(0xFF4285F4);
  static const Color _green = Color(0xFF34A853);
  static const Color _yellow = Color(0xFFFBBC05);
  static const Color _red = Color(0xFFEA4335);

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.shortestSide / 24.0;
    canvas.save();
    canvas.scale(scale);

    final paint = Paint()
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    paint.color = _blue;
    canvas.drawPath(
      Path()
        ..moveTo(22.56, 12.25)
        ..cubicTo(22.56, 11.47, 22.49, 10.72, 22.36, 10)
        ..lineTo(12, 10)
        ..lineTo(12, 14.26)
        ..lineTo(17.92, 14.26)
        ..cubicTo(17.66, 15.63, 16.88, 16.79, 15.71, 17.57)
        ..lineTo(15.71, 20.34)
        ..lineTo(19.28, 20.34)
        ..cubicTo(21.36, 18.42, 22.56, 15.6, 22.56, 12.25)
        ..close(),
      paint,
    );

    paint.color = _green;
    canvas.drawPath(
      Path()
        ..moveTo(12, 23)
        ..cubicTo(14.97, 23, 17.46, 22.02, 19.28, 20.34)
        ..lineTo(15.71, 17.57)
        ..cubicTo(14.73, 18.23, 13.48, 18.63, 12, 18.63)
        ..cubicTo(9.14, 18.63, 6.71, 16.7, 5.84, 14.1)
        ..lineTo(2.18, 14.1)
        ..lineTo(2.18, 16.94)
        ..cubicTo(3.99, 20.53, 7.7, 23, 12, 23)
        ..close(),
      paint,
    );

    paint.color = _yellow;
    canvas.drawPath(
      Path()
        ..moveTo(5.84, 14.1)
        ..cubicTo(5.62, 13.44, 5.49, 12.74, 5.49, 12)
        ..cubicTo(5.49, 11.26, 5.62, 10.56, 5.84, 9.9)
        ..lineTo(5.84, 7.06)
        ..lineTo(2.18, 7.06)
        ..cubicTo(1.43, 8.55, 1, 10.22, 1, 12)
        ..cubicTo(1, 13.78, 1.43, 15.45, 2.18, 16.94)
        ..lineTo(5.84, 14.1)
        ..close(),
      paint,
    );

    paint.color = _red;
    canvas.drawPath(
      Path()
        ..moveTo(12, 5.38)
        ..cubicTo(13.62, 5.38, 15.06, 5.94, 16.21, 7.02)
        ..lineTo(19.36, 3.87)
        ..cubicTo(17.45, 2.09, 14.97, 1, 12, 1)
        ..cubicTo(7.7, 1, 3.99, 3.47, 2.18, 7.06)
        ..lineTo(5.84, 9.9)
        ..cubicTo(6.71, 7.3, 9.14, 5.38, 12, 5.38)
        ..close(),
      paint,
    );

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GoogleMarkPainter oldDelegate) => false;
}
