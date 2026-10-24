import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/onboarding_screen.dart';
import '../services/onboarding_repository.dart';
import '../services/preferences_store.dart';
import '../services/user_type_actions.dart';

/// Wraps the app. The first time a user arrives (after login, register or
/// "Continue as guest") and has not finished onboarding, it shows
/// [OnboardingScreen] INSTEAD of [child]. When onboarding finishes (or is
/// skipped) it shows [child].
///
/// The onboarding is NOT pushed as a separate route on purpose: the login and
/// register screens call Navigator.popUntil(first) right after signing in, and
/// that call would close a pushed onboarding page the moment it appeared.
/// Showing it inside this widget means nothing can pop it by accident.
///
/// Because the repository saves "completed" on this device (guest) or in
/// Firestore (account), the questions are not asked again.
class OnboardingGate extends StatefulWidget {
  final Widget child;
  const OnboardingGate({super.key, required this.child});

  @override
  State<OnboardingGate> createState() => _OnboardingGateState();
}

class _OnboardingGateState extends State<OnboardingGate> {
  bool _showOnboarding = false;

  @override
  void initState() {
    super.initState();
    unawaited(_check());
  }

  Future<void> _check() async {
    final repo = OnboardingRepository.instance;

    try {
      // Knows whether this user already did onboarding (also moves a guest's
      // answers into a newly registered account). Do not block forever on a
      // bad connection.
      await repo.whenReady().timeout(const Duration(seconds: 8));
    } catch (_) {
      return; // could not find out, so do not nag the user
    }

    if (repo.isCompleted) {
      // Existing user: give them the preset categories of their type once.
      unawaited(_syncCategories());
      return;
    }
    if (!mounted) return;
    setState(() => _showOnboarding = true);
  }

  Future<void> _syncCategories() async {
    try {
      await PreferencesStore.load().timeout(const Duration(seconds: 8));
    } catch (_) {}
    await syncCategoriesForRole(PreferencesStore.role.value, onlyIfNew: true);
  }

  void _finished() {
    if (mounted) setState(() => _showOnboarding = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_showOnboarding) return OnboardingScreen(onFinished: _finished);
    return widget.child;
  }
}