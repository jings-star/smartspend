import 'dart:async';

import '../models/onboarding_profile.dart';
import '../models/tx_category.dart';
import 'category_store.dart';
import 'onboarding_defaults.dart';
import 'onboarding_repository.dart';
import 'preferences_store.dart';

/// The extra categories of a user type (Tuition & Fees, Rent...), plus the
/// income types the user picked in onboarding that still fit the new type.
List<TxCategory> _extrasFor(String role) {
  final saved = OnboardingRepository.instance.profile;
  final allowed = OnboardingDefaults.incomeOptionsFor(role);
  return OnboardingDefaults.categoriesFor(
    OnboardingProfile(
      completed: true,
      role: role,
      incomeTypes: [
        for (final t in saved?.incomeTypes ?? const <String>[])
          if (allowed.contains(t)) t,
      ],
      goal: saved?.goal ?? '',
    ),
  );
}

/// Makes the PRESET categories match [role]. Categories the user added or
/// edited are kept. With [onlyIfNew] it only runs for an account that was
/// never set up for a type (existing users, once).
Future<void> syncCategoriesForRole(String role,
    {bool onlyIfNew = false}) async {
  try {
    final store = CategoryStore.instance;
    if (onlyIfNew) {
      await store.ensureRole(role, extras: _extrasFor(role));
    } else {
      await store.applyRole(role, extras: _extrasFor(role));
    }
  } catch (_) {
    // Offline: the role is still saved; categories update next time.
  }
}

/// Call this when the user picks a new type in Preferences.
Future<void> changeUserType(String role) async {
  PreferencesStore.role.value = role;
  unawaited(PreferencesStore.save());
  await syncCategoriesForRole(role);
}