import 'dart:async';

import 'package:flutter/foundation.dart';

import 'ai_service.dart';
import 'preferences_store.dart';
import 'profile_input_builder.dart';
import 'transaction_repository.dart';


class FinancialProfileStore {
  FinancialProfileStore._();

  static final ValueNotifier<FinancialProfile?> profile = ValueNotifier(null);

  static final ValueNotifier<bool> failed = ValueNotifier(false);

  static bool _started = false;
  static int _request = 0;
  static Timer? _debounce;

  static void start() {
    if (_started) return;
    _started = true;
    TransactionRepository.instance.addListener(_schedule);
    PreferencesStore.role.addListener(_schedule);
    PreferencesStore.currency.addListener(_schedule);
    refresh();
  }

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
      failed.value = profile.value == null;
    }
  }

  static void reset() {
    _request++;
    _debounce?.cancel();
    profile.value = null;
    failed.value = false;
  }
}
