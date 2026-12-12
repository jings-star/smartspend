import 'dart:async';

import 'package:flutter/material.dart';

import '../screens/onboarding_screen.dart';
import '../services/onboarding_repository.dart';
import '../services/preferences_store.dart';
import '../services/user_type_actions.dart';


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