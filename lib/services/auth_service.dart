// lib/services/auth_service.dart  — REPLACEMENT FILE (same path, same name)
//
// ADDED in this revision (everything else is unchanged):
//   * "Stay signed in" support: a flag in SharedPreferences that decides whether
//     a saved Firebase session is used on the next launch.
//   * `tryAutoSignIn()` — called once when the app opens. Returns why it did or
//     did not restore a session, so the login screen can react properly
//     (e.g. send an unverified user to the verify screen instead of home).
//   * `lastEmail` — remembered so the login form can prefill the last account.
//   * `signOut()` now clears the flag, so an explicit Logout is respected.
//
// How persistence works on Android: Firebase Auth already keeps the session on
// disk between launches. That is *not* the same as "stay signed in" — it means a
// session is always there. This flag is what decides whether we USE it.

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/user_model.dart';
import 'firestore_service.dart';
import 'location_service.dart';
import 'trip_broadcast.dart';
import 'offline_cache.dart';
import 'passenger_location_service.dart';

/// Why [AuthService.tryAutoSignIn] did or did not restore a session.
enum AutoSignInResult {
  /// Session restored, profile loaded — go straight to the home screen.
  signedIn,

  /// No saved Firebase session at all.
  noSession,

  /// A session exists but the user did not tick "Stay signed in".
  notRemembered,

  /// Signed in, but the email was never verified.
  unverified,

  /// Signed in, but the Firestore profile is missing.
  noProfile,
}

/// Outcome of an auto sign-in attempt.
class AutoSignInOutcome {
  const AutoSignInOutcome(this.result, [this.user]);

  final AutoSignInResult result;
  final AppUser? user;

  bool get isSignedIn => result == AutoSignInResult.signedIn && user != null;
}

class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  static const String _kStaySignedIn = 'auth.staySignedIn';
  static const String _kLastEmail = 'auth.lastEmail';

  User? get currentUser => _auth.currentUser;
  Stream<User?> get authState => _auth.authStateChanges();

  // ---------------------------------------------------------------------
  // one phone, many accounts
  //
  // You sign in as the admin, then as driver #1 ... #6 from the same device.
  // Two pieces of device-wide state used to survive a logout and leak into the
  // next account:
  //   * the offline bus cache - every account read the same cached pins, which
  //     is one reason several buses appeared on one single point;
  //   * the still-running GPS broadcast - the previous account kept writing
  //     positions after logout.
  // Both are now bound to the signed-in account and cleared on the way out.
  // ---------------------------------------------------------------------

  /// Bind all device-local state to this account. Safe to call repeatedly.
  Future<void> _bindToAccount(AppUser profile) async {
    await OfflineCache.setOwner(profile.uid);
  }

  // ==================== STAY SIGNED IN ====================

  /// Whether a saved session should be reused on the next launch.
  /// Defaults to true so a first-time user is not surprised by being logged out.
  Future<bool> isStaySignedInEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kStaySignedIn) ?? true;
  }

  /// Persist the user's choice from the login checkbox.
  Future<void> setStaySignedIn(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kStaySignedIn, value);
  }

  /// The email of the last account that signed in, for prefilling the form.
  Future<String?> get lastEmail async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kLastEmail);
  }

  Future<void> rememberEmail(String email) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kLastEmail, email.trim());
  }

  /// Forgets the saved email (used by an explicit Logout).
  Future<void> forgetLastEmail() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kLastEmail);
  }

  /// Called once when the app opens.
  ///
  /// Returns [AutoSignInOutcome]; the caller decides where to navigate.
  /// If the user is not remembered, any lingering session is signed out so the
  /// next person to open the app cannot get in without credentials.
  Future<AutoSignInOutcome> tryAutoSignIn() async {
    final remember = await isStaySignedInEnabled();
    final user = _auth.currentUser;

    if (user == null) return const AutoSignInOutcome(AutoSignInResult.noSession);

    if (!remember) {
      // A session exists but must not be reused: drop it.
      await _auth.signOut();
      return const AutoSignInOutcome(AutoSignInResult.notRemembered);
    }

    // Email/password accounts must be verified; phone accounts have no email.
    final isPhoneUser = user.phoneNumber != null;
    if (!isPhoneUser) {
      try {
        await user.reload();
      } catch (_) {
        // offline: keep going with the cached state
      }
      final fresh = _auth.currentUser;
      if (fresh == null) {
        return const AutoSignInOutcome(AutoSignInResult.noSession);
      }
      if (!fresh.emailVerified) {
        return const AutoSignInOutcome(AutoSignInResult.unverified);
      }
    }

    final profile = await getProfile(user.uid);
    if (profile == null) {
      await _auth.signOut();
      return const AutoSignInOutcome(AutoSignInResult.noProfile);
    }

    return AutoSignInOutcome(AutoSignInResult.signedIn, profile);
  }

  // ==================== PROFILE ====================

  Future<AppUser?> getProfile(String uid) async {
    final doc = await _db.collection('users').doc(uid).get();
    if (!doc.exists) return null;
    final profile = AppUser.fromMap(doc.data()!);
    // Covers the "stay signed in" restore path as well as a fresh login.
    await _bindToAccount(profile);
    return profile;
  }

  // ==================== EMAIL + PASSWORD ====================

  Future<AppUser> signIn(String email, String password) async {
    final cred = await _auth.signInWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );
    final profile = await getProfile(cred.user!.uid);
    if (profile == null) {
      // Do not leave a half-finished session behind.
      await _auth.signOut();
      throw Exception('User profile not found.');
    }
    await _bindToAccount(profile);
    return profile;
  }

  Future<AppUser> register({
    required String email,
    required String password,
    required String username,
    required String displayName,
    UserRole role = UserRole.passenger,
  }) async {
    final cred = await _auth.createUserWithEmailAndPassword(
      email: email.trim(),
      password: password,
    );

    // Send verification email
    await cred.user!.sendEmailVerification();

    final user = AppUser(
      uid: cred.user!.uid,
      username: username,
      displayName: displayName,
      role: role,
    );
    await _db.collection('users').doc(user.uid).set(user.toMap());
    await cred.user!.updateDisplayName(displayName);
    return user;
  }

  /// Signs out. By default this also clears the remembered account, because an
  /// explicit Logout should not silently sign the user back in next launch.
  Future<void> signOut({bool forgetMe = true}) async {
    if (forgetMe) {
      await setStaySignedIn(false);
    }
    // 1. Stop every GPS broadcast. Otherwise the account that just logged out
    //    keeps publishing positions and another bus looks like it is standing
    //    at the same place.
    LocationService.stopAll();
    TripBroadcast.stop(); // ROUND-17: the live trip outlives screens, so
    // signing out has to end it explicitly.
    // 2. Throw away cached buses, whichever account wrote them, and drop the
    //    shared Firestore bus listener so the next account starts clean.
    await OfflineCache.clearAll();
    FirestoreService.resetBusCache();
    // 3. Delete any location this account shared with a bus crew ("I'm waiting
    //    for the bus"). On the one test phone all roles share an install, so the
    //    next account must not inherit the previous one's pin.
    final uid = _auth.currentUser?.uid;
    if (uid != null && uid.isNotEmpty) {
      await PassengerLocationService().clearMine(uid);
    }
    // 4. End the Firebase session.
    await _auth.signOut();
  }

  // ==================== GOOGLE SIGN-IN ====================

  /// Google Sign-In 7.x may only be initialised ONCE per process; a second call
  /// throws. Memoise the future so repeated taps are harmless.
  static Future<void>? _googleInit;

  Future<void> ensureGoogleInitialized() {
    return _googleInit ??= () async {
      try {
        await GoogleSignIn.instance.initialize();
      } catch (_) {
        // On web a clientId is required and is provided through index.html;
        // a failure here is reported by [googleErrorMessage] at tap time, not
        // by crashing the login screen during warm-up.
        _googleInit = null;
      }
    }();
  }

  /// Turns a Google failure into text worth showing. `null` = say nothing
  /// (the user simply cancelled).
  static String? googleErrorMessage(Object error) {
    if (error is GoogleSignInException) {
      switch (error.code) {
        case GoogleSignInExceptionCode.canceled:
          return null;
        case GoogleSignInExceptionCode.clientConfigurationError:
          return 'Google Sign-In is not set up for this build. Add this '
              'client id to web/index.html.';
        case GoogleSignInExceptionCode.providerConfigurationError:
          return 'Google Sign-In is misconfigured. Enable the Google provider '
              'in the Firebase console.';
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

    // google_sign_in 7.x on Android: the web OAuth client (client_type 3) is
    // missing from google-services.json.
    if (text.contains('serverClientId') ||
        text.contains('client_type 3') ||
        text.contains('GoogleServicesFile')) {
      return 'Google Sign-In needs the web OAuth client (client_type 3) from '
          'google-services.json. Enable Google in Firebase and download the '
          'file again.';
    }

    // google_sign_in on web: <meta name="google-signin-client_id"> is missing.
    if (text.contains('ClientID not set') ||
        text.contains('clientId') ||
        text.contains('google-signin-client_id')) {
      return 'The Google client id is missing: add the meta tag with '
          'google-signin-client_id to web/index.html.';
    }

    return 'Google Sign-In failed: $text';
  }

  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    final user = _auth.currentUser;
    if (user == null || user.email == null) {
      throw Exception('Not logged in.');
    }
    final cred = EmailAuthProvider.credential(
      email: user.email!,
      password: currentPassword,
    );
    await user.reauthenticateWithCredential(cred);
    await user.updatePassword(newPassword);
  }

  /// Send a password reset link to the given email.
  Future<void> sendPasswordResetEmail(String email) async {
    await _auth.sendPasswordResetEmail(email: email.trim());
  }

  /// Resend the email verification link to the current user.
  Future<void> sendEmailVerification() async {
    final user = _auth.currentUser;
    if (user != null && !user.emailVerified) {
      await user.sendEmailVerification();
    }
  }

  /// Check if the current user has verified their email.
  bool get isEmailVerified => _auth.currentUser?.emailVerified ?? false;

  /// Reload the current user's data from Firebase (to refresh emailVerified).
  Future<void> reloadUser() async {
    await _auth.currentUser?.reload();
  }

  // ==================== PHONE AUTH ====================
  //
  // REMOVED on request: OTP / phone-number sign-in.
  // Mobile-number sign-in (verifyPhoneNumber, signInWithOtp and
  // ensurePhoneUserProfile) has been deleted, together with the "Sign in with
  // Phone" button on the login screen. Email/password and Google are the only
  // ways in now, and both still honour the "Stay signed in" checkbox.
}
