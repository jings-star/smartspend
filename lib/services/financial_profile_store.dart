import 'dart:async';

import 'package:flutter/foundation.dart';

import 'ai_service.dart';
import 'preferences_store.dart';
import 'profile_input_builder.dart';
import 'transaction_repository.dart';

/// Holds the latest AI financial profile (label + tips) for the signed-in user.
///
///   FinancialProfileStore.start();                      // once, e.g. in initState
///   FinancialProfileStore.profile                       // ValueNotifier<FinancialProfile?>
///
/// It reloads by itself when transactions change, or when the user changes
/// type or currency in Preferences. Call [reset] on logout.
class FinancialProfileStore {
  FinancialProfileStore._();

  /// The latest result. null = not loaded yet (or the server could not be reached).
  static final ValueNotifier<FinancialProfile?> profile = ValueNotifier(null);

  /// true when the last attempt failed and there is nothing to show yet.
  static final ValueNotifier<bool> failed = ValueNotifier(false);

  static bool _started = false;
  static int _request = 0; // lets us ignore answers that arrive late
  static Timer? _debounce;

  static void start() {
    if (_started) return;
    _started = true;
    TransactionRepository.instance.addListener(_schedule);
    PreferencesStore.role.addListener(_schedule);
    PreferencesStore.currency.addListener(_schedule);
    refresh();
  }

  /// Firestore can notify several times in a row, so wait a moment first.
  static void _schedule() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), refresh);
  }

  static Future<void> refresh() async {
    final id = ++_request;
    final input = buildProfileInput(TransactionRepository.instance.items);
    try {
      final result = await fetchFinancialProfile(input);
      if (id != _request) return;
      profile.value = result;
      failed.value = false;
    } catch (_) {
      if (id != _request) return;
      // Keep the last good result if there is one.
      failed.value = profile.value == null;
    }
  }

  /// Forget the previous user's result (call on logout).
  static void reset() {
    _request++; // drop any answer still on its way
    _debounce?.cancel();
    profile.value = null;
    failed.value = false;
  }
}
