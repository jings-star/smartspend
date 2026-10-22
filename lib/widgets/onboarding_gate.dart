import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/onboarding_screen.dart';
import '../services/onboarding_repository.dart';

/// Wraps the app. The first time a user arrives (after login, register or
/// "Continue as guest") and has not finished onboarding, it opens
/// [OnboardingScreen] on top of [child]. When onboarding finishes (or is
/// skipped) the screen pops itself and the user lands on [child].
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
  @override
  void initState() {
    super.initState();
    // Wait for the first frame so we can push a route safely.
    WidgetsBinding.instance.addPostFrameCallback((_) => _check());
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

    if (!mounted || repo.isCompleted) return;

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => const OnboardingScreen(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
