import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

/// A short, friendly error message the screens can show as it is.
class AuthException implements Exception {
  final String message;

  AuthException(this.message);

  @override
  String toString() => message;
}

/// Talks to Firebase Authentication (the "ID card office") and saves each
/// user's profile in Firestore (users / {user id}).
/// The screens call these same functions as before, so they do not change.
class AuthService {
  final FirebaseAuth _auth = FirebaseAuth.instance;

  Future<void> signIn({
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      // Accounts made before the profile existed get one now.
      final user = credential.user;
      if (user != null) await _saveProfile(user);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_friendlyMessage(e));
    }
  }

  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) async {
    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final user = credential.user;
      if (user == null) return;

      // Save the name on the new account.
      await user.updateDisplayName(name);

      // Save the profile in Firestore (your USERS table).
      await _saveProfile(user, name: name);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_friendlyMessage(e));
    }
  }

  /// Logs in with a Google account (no extra package needed).
  /// Returns true when signed in, false if the user closed the window.
  Future<bool> signInWithGoogle() async {
    try {
      final provider = GoogleAuthProvider();

      // Chrome opens a popup. A phone opens the browser and comes back.
      final credential = kIsWeb
          ? await _auth.signInWithPopup(provider)
          : await _auth.signInWithProvider(provider);

      // Make sure this user has a profile document (first time only).
      final user = credential.user;
      if (user != null) await _saveProfile(user);
      return true;
    } on FirebaseAuthException catch (e) {
      // The user just closed the window: not an error.
      const cancelled = {
        'popup-closed-by-user',
        'cancelled-popup-request',
        'canceled',
        'web-context-canceled',
        'web-context-cancelled',
      };
      if (cancelled.contains(e.code)) return false;
      throw AuthException(_friendlyMessage(e));
    }
  }

  /// Sends a password reset link to [email].
  /// If the email is not registered we still act as if it worked, so nobody
  /// can use this screen to find out which emails have accounts.
  Future<void> sendPasswordReset({required String email}) async {
    try {
      await _auth.sendPasswordResetEmail(email: email);
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') return;
      throw AuthException(_friendlyMessage(e));
    }
  }

  Future<void> signOut() => _auth.signOut();

  /// Creates  users / {uid}  with the user's details, only if it does not
  /// exist yet. If saving fails, login still works (we just print the reason).
  Future<void> _saveProfile(User user, {String? name}) async {
    try {
      final ref = FirebaseFirestore.instance.collection('users').doc(user.uid);

      final snapshot = await ref.get();
      if (snapshot.exists) return; // already saved before

      await ref.set({
        'userID': user.uid,
        'name': name ?? user.displayName ?? '',
        'email': user.email ?? '',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('Could not save profile: $e');
    }
  }

  /// Turns Firebase's error codes into normal sentences.
  String _friendlyMessage(FirebaseAuthException e) {
    // The real reason is printed in the Debug Console to help you fix problems.
    debugPrint('Firebase Auth error code: ${e.code}');

    switch (e.code) {
      case 'invalid-email':
        return 'That email address is not valid.';
      case 'user-not-found':
      case 'wrong-password':
      case 'invalid-credential':
        return 'Wrong email or password.';
      case 'email-already-in-use':
        return 'An account with this email already exists.';
      case 'weak-password':
        return 'Please choose a stronger password.';
      case 'too-many-requests':
        return 'Too many tries. Please wait a moment and try again.';
      case 'network-request-failed':
        return 'No internet connection.';
      case 'popup-blocked':
        return 'The sign-in window was blocked. Please allow pop-ups and try again.';
      case 'account-exists-with-different-credential':
        return 'This email already has an account. Log in with your email and password.';
      case 'operation-not-allowed':
        return 'Google sign-in is not turned on yet.';
      case 'unauthorized-domain':
        return 'This website address is not allowed for sign-in yet.';
      default:
        return 'Something went wrong. Please try again.';
    }
  }
}