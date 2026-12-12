import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';

class AuthException implements Exception {
  final String message;

  AuthException(this.message);

  @override
  String toString() => message;
}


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

      await user.updateDisplayName(name);

      await _saveProfile(user, name: name);
    } on FirebaseAuthException catch (e) {
      throw AuthException(_friendlyMessage(e));
    }
  }

bool _googleReady = false;

Future<bool> signInWithGoogle() async {
  try {
    if (!_googleReady) {
      await GoogleSignIn.instance.initialize(
        serverClientId: '550334270761-lb0c6ug8f2t4lab7hvov8cjr4g807iqe.apps.googleusercontent.com',
      );
      _googleReady = true;
    }

    final googleUser = await GoogleSignIn.instance.authenticate();
    final idToken = googleUser.authentication.idToken;

    final credential = await _auth.signInWithCredential(
      GoogleAuthProvider.credential(idToken: idToken),
    );

    final user = credential.user;
    if (user != null) await _saveProfile(user);
    return true;
  } on GoogleSignInException catch (e) {
    if (e.code == GoogleSignInExceptionCode.canceled) return false;
    throw AuthException('Google sign-in failed. Please try again.');
  } on FirebaseAuthException catch (e) {
    throw AuthException(_friendlyMessage(e));
  }
}

  Future<bool> emailExists(String email) async {
    final trimmed = email.trim();
    final lower = trimmed.toLowerCase();
    try {
      final result = await FirebaseFirestore.instance
          .collection('users')
          .where('email', whereIn: {trimmed, lower}.toList())
          .limit(1)
          .get();
      return result.docs.isNotEmpty;
    } catch (e) {
      debugPrint('Could not check the email: $e');
      return true;
    }
  }

  Future<void> sendPasswordReset({required String email}) async {
    const notFound = 'No account found with this email.';

    if (!await emailExists(email)) throw AuthException(notFound);

    try {
      await _auth.sendPasswordResetEmail(email: email.trim());
    } on FirebaseAuthException catch (e) {
      if (e.code == 'user-not-found') throw AuthException(notFound);
      throw AuthException(_friendlyMessage(e));
    }
  }

  Future<void> signOut() => _auth.signOut();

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

  String _friendlyMessage(FirebaseAuthException e) {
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