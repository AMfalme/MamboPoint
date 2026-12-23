import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../../../core/utils/error_mapper.dart';

/// Handles Firebase Authentication operations: email/password sign in,
/// sign up, Google sign in, and sign out.
///
/// Every method throws [AppException] with a user-safe message, never raw
/// Firebase exceptions.
class AuthRepository {
  AuthRepository({
  FirebaseAuth? auth,
  GoogleSignIn? googleSignIn,
})  : _auth = auth ?? FirebaseAuth.instance,
      _googleSignIn = googleSignIn ??
          (kIsWeb ? null : GoogleSignIn());

final FirebaseAuth _auth;
final GoogleSignIn? _googleSignIn;

  /// The currently signed-in Firebase user, or null.
  User? get currentUser => _auth.currentUser;

  /// Emits whenever the auth state changes (sign in, sign out, token refresh).
  Stream<User?> get authStateChanges => _auth.authStateChanges();

  // ---------------------------------------------------------------------------
  // Email / Password
  // ---------------------------------------------------------------------------

  /// Signs in with [email] and [password]. Returns the [User] on success.
  Future<User> signInWithEmail({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      return credential.user!;
    } on FirebaseAuthException catch (e, stackTrace) {
      debugPrint('FIREBASE SIGN-IN ERROR: ${e.code}');
      debugPrint('MESSAGE: ${e.message}');
      debugPrintStack(stackTrace: stackTrace);

      throw mapError(e, fallbackMessage: ErrorMessages.signIn);
    } catch (e, stackTrace) {
      debugPrint('SIGN-IN ERROR: $e');
      debugPrintStack(stackTrace: stackTrace);

      throw mapError(e, fallbackMessage: ErrorMessages.signIn);
    }
  }

  /// Creates a new account with [email] and [password], then updates the
  /// display name. Returns the authenticated [User] on success.
  ///
  /// Note: This method only creates the Firebase Authentication account.
  /// Firestore profile creation (with the selected account type) happens
  /// in `UserRepository.createUserProfile` immediately afterwards; this
  /// repository stays purely about authentication.
  Future<User> signUpWithEmail({
    required String email,
    required String password,
    required String displayName,
  }) async {
    try {
      debugPrint('SIGN-UP: Creating Firebase Authentication account...');

      final credential = await _auth.createUserWithEmailAndPassword(
        email: email.trim(),
        password: password,
      );

      final user = credential.user!;

      debugPrint('SIGN-UP: Authentication account created.');
      debugPrint('SIGN-UP UID: ${user.uid}');
      debugPrint('SIGN-UP: Updating display name...');

      await user.updateDisplayName(displayName.trim());
      await user.reload();

      final updatedUser = _auth.currentUser;

      if (updatedUser == null) {
        throw StateError(
          'Firebase user was unavailable after account creation.',
        );
      }

      debugPrint('SIGN-UP: Completed successfully.');
      debugPrint('SIGN-UP UID: ${updatedUser.uid}');

      return updatedUser;
    } on FirebaseAuthException catch (e, stackTrace) {
      debugPrint('FIREBASE SIGN-UP ERROR: ${e.code}');
      debugPrint('MESSAGE: ${e.message}');
      debugPrintStack(stackTrace: stackTrace);

      throw mapError(
        e,
        fallbackMessage: "We couldn't create your account.",
      );
    } catch (e, stackTrace) {
      debugPrint('SIGN-UP ERROR: $e');
      debugPrint('STACK TRACE: $stackTrace');
      debugPrintStack(stackTrace: stackTrace);

      throw mapError(
        e,
        fallbackMessage: "We couldn't create your account.",
      );
    }
  }

  // ---------------------------------------------------------------------------
  // Google Sign-In
  // ---------------------------------------------------------------------------

  /// Signs in with Google. Returns the [User] on success.
  ///
  /// Requires platform configuration:
  /// - Android: SHA-1 fingerprint in Firebase console.
  /// - Web: OAuth 2.0 client ID configured in Firebase.
  /// - iOS: App Store ID and URL scheme in Firebase console.
  ///
  /// [additionalUserInfo.isNewUser] on the returned credential tells the
  /// caller whether this sign-in just created the account; callers use it
  /// to create a Firestore profile only for brand-new Google users and
  /// never overwrite an existing one.
 Future<UserCredential> signInWithGoogleCredential() async {
  try {
    // FLUTTER WEB
    if (kIsWeb) {
      final GoogleAuthProvider googleProvider =
          GoogleAuthProvider();

      googleProvider.addScope('email');
      googleProvider.addScope('profile');

      return await _auth.signInWithPopup(googleProvider);
    }

    // ANDROID / IOS
    final GoogleSignInAccount? googleUser =
        await _googleSignIn!.signIn();

    if (googleUser == null) {
      throw const AppException(
        userMessage: 'Sign-in was cancelled.',
        code: 'cancelled-by-user',
      );
    }

    final GoogleSignInAuthentication googleAuth =
        await googleUser.authentication;

    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );

    return await _auth.signInWithCredential(credential);

  } on FirebaseAuthException catch (e, stackTrace) {
    debugPrint('FIREBASE GOOGLE SIGN-IN ERROR: ${e.code}');
    debugPrint('MESSAGE: ${e.message}');
    debugPrintStack(stackTrace: stackTrace);

    throw mapError(
      e,
      fallbackMessage: ErrorMessages.signIn,
    );

  } catch (e, stackTrace) {
    debugPrint('GOOGLE SIGN-IN ERROR: $e');
    debugPrintStack(stackTrace: stackTrace);

    throw mapError(
      e,
      fallbackMessage: ErrorMessages.signIn,
    );
  }
}
  /// Signs in with Google and returns the [User] (see
  /// [signInWithGoogleCredential] for the new-user signal).
  Future<User> signInWithGoogle() async {
    final UserCredential credential = await signInWithGoogleCredential();
    return credential.user!;
  }

  // ---------------------------------------------------------------------------
  // Sign Out
  // ---------------------------------------------------------------------------

  /// Signs the current user out of Firebase and Google.
   Future<void> signOut() async {
  try {
    await _auth.signOut();

    if (!kIsWeb) {
      await _googleSignIn?.signOut();
    }
  } catch (e, stackTrace) {
    debugPrint('SIGN-OUT ERROR: $e');
    debugPrintStack(stackTrace: stackTrace);

    await _auth.signOut();
  }
}
}