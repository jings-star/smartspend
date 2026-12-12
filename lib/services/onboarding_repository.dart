import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/onboarding_profile.dart';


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
      } else {
        // Brand-new account (no onboarding document yet): leave
        // _cloudProfile empty so the onboarding screen is shown.
        // We do NOT copy the guest's answers any more. A guest flag that is
        // left on the device (for example after another user logged out)
        // used to mark every new account as "already finished".
        _cloudProfile = null;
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

  /// Call right BEFORE signing out. The person becomes a guest on this device,
  /// so they must not be asked the onboarding questions again. The guest
  /// starts from the default settings (the same ones PreferencesStore.reset()
  /// applies), so nothing from the logged-out account is carried over.
  /// (Set in memory first, so the gate sees it the moment sign-out happens.)
  Future<void> prepareGuestAfterLogout() async {
    if (_guestProfile?.completed == true) return;
    const profile = OnboardingProfile(completed: true);
    _guestProfile = profile;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_guestKey, jsonEncode(profile.toMap()));
    } catch (e) {
      debugPrint('Could not save guest onboarding: $e');
    }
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