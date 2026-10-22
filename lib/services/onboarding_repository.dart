import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/onboarding_profile.dart';

/// Remembers the onboarding answers.
///
///   Guest      -> saved on this device (so the questions are not asked again
///                 every time the app opens)
///   Logged in  -> saved in Firestore:  users / {id} / meta / onboarding
///
/// If a guest already answered and then registers, the answers move to the
/// new account automatically, so the questions are not asked twice.
class OnboardingRepository extends ChangeNotifier {
  OnboardingRepository._() {
    _guestLoad = _loadGuest();
    FirebaseAuth.instance.authStateChanges().listen(_onUserChanged);
  }
  static final OnboardingRepository instance = OnboardingRepository._();

  static const String _guestKey = 'onboarding_profile';

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  OnboardingProfile? _guestProfile;
  OnboardingProfile? _cloudProfile;
  late final Future<void> _guestLoad;
  Future<void>? _cloudLoad;
  String? _loadedUid;

  bool get _loggedIn => FirebaseAuth.instance.currentUser != null;

  /// The answers of whoever is using the app now (null = not answered yet).
  OnboardingProfile? get profile => _loggedIn ? _cloudProfile : _guestProfile;

  bool get isCompleted => profile?.completed ?? false;

  DocumentReference<Map<String, dynamic>> _doc(String uid) {
    return _db.collection('users').doc(uid).collection('meta').doc('onboarding');
  }

  // ----------------------------------------------------------------
  // LOADING
  // ----------------------------------------------------------------

  /// Waits until we know whether this user already did the onboarding.
  Future<void> whenReady() async {
    await _guestLoad;
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) await _ensureCloudLoaded(user.uid);
  }

  Future<void> _loadGuest() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(_guestKey);
      if (text != null) {
        _guestProfile = OnboardingProfile.fromMap(
          jsonDecode(text) as Map<String, dynamic>,
        );
      }
    } catch (e) {
      debugPrint('Could not read onboarding from this device: $e');
    }
    notifyListeners();
  }

  void _onUserChanged(User? user) {
    _loadedUid = null;
    _cloudLoad = null;
    _cloudProfile = null;
    notifyListeners();
  }

  Future<void> _ensureCloudLoaded(String uid) {
    if (_loadedUid != uid || _cloudLoad == null) {
      _loadedUid = uid;
      _cloudProfile = null;
      _cloudLoad = _loadCloud(uid);
    }
    return _cloudLoad!;
  }

  Future<void> _loadCloud(String uid) async {
    try {
      final snapshot = await _doc(uid).get();
      final data = snapshot.data();

      if (snapshot.exists && data != null) {
        _cloudProfile = OnboardingProfile.fromMap(data);
      } else if (_guestProfile?.completed == true) {
        // The guest already answered: move the answers to the new account.
        final moved = _guestProfile!;
        await _doc(uid).set({...moved.toMap(), 'userID': uid});
        _cloudProfile = moved;
        await _clearGuest();
      }
    } catch (e) {
      debugPrint('Could not load onboarding: $e');
    }
    notifyListeners();
  }

  Future<void> _clearGuest() async {
    _guestProfile = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_guestKey);
  }

  // ----------------------------------------------------------------
  // SAVING
  // ----------------------------------------------------------------

  Future<void> save(OnboardingProfile profile) async {
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      _guestProfile = profile;
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_guestKey, jsonEncode(profile.toMap()));
      return;
    }

    _cloudProfile = profile;
    notifyListeners();
    await _doc(user.uid).set(
      {...profile.toMap(), 'userID': user.uid},
      SetOptions(merge: true),
    );
  }
}
