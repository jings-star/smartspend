import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared preferences so the Profile page and Preferences page always match.
class PreferencesStore {
  static const _themeKey = 'smartspend_theme';
  static const _currencyKey = 'smartspend_currency';
  static const _budgetStyleKey = 'smartspend_budget_style';
  static const _roleKey = 'smartspend_role';
  static const _languageKey = 'smartspend_language';

  /// The budgeting styles a user can choose from. Onboarding and the
  /// Preferences page both read THIS list, so a style picked in one place
  /// always exists (and shows as selected) in the other.
  static const budgetStyles = [
    '50 / 30 / 20 Rule',
    'Zero-Based Budgeting',
    'Pay Yourself First',
    'Envelope Method',
  ];

  static final currency = ValueNotifier<String>('MYR');
  static final budgetStyle = ValueNotifier<String>('50 / 30 / 20 Rule');
  static final role = ValueNotifier<String>('Student');
  static final language = ValueNotifier<String>('English');
  static final theme = ValueNotifier<String>('Light'); // Light | Dark | System

  static ThemeMode toThemeMode(String t) => switch (t) {
    'Dark' => ThemeMode.dark,
    // 'System' => ThemeMode.system,
    _ => ThemeMode.light,
  };

  /// Restores preferences that must be available before the first screen.
  static Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    // Also restored on this device, so a guest keeps what they chose in
    // onboarding / Preferences after closing the app. (A logged-in user's
    // values are replaced by the ones in Firestore when load() runs.)
    theme.value = prefs.getString(_themeKey) ?? theme.value;
    currency.value = prefs.getString(_currencyKey) ?? currency.value;
    budgetStyle.value = prefs.getString(_budgetStyleKey) ?? budgetStyle.value;
    role.value = prefs.getString(_roleKey) ?? role.value;
    language.value = prefs.getString(_languageKey) ?? language.value;
  }

  static DocumentReference<Map<String, dynamic>>? get _doc {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return null; // guest: memory only
    return FirebaseFirestore.instance.collection('users').doc(u.uid);
  }

  /// Call after login (and on app start when already logged in).
  static Future<void> load() async {
    final doc = _doc;
    if (doc == null) return;
    try {
      final data =
          (await doc.get()).data()?['preferences'] as Map<String, dynamic>?;
      if (data == null) return;
      currency.value = (data['currency'] as String?) ?? currency.value;
      budgetStyle.value = (data['budgetStyle'] as String?) ?? budgetStyle.value;
      role.value = (data['role'] as String?) ?? role.value;
      language.value = (data['language'] as String?) ?? language.value;
      theme.value = (data['theme'] as String?) ?? theme.value;
    } catch (_) {
      // offline: keep current values
    }
  }

  /// Call after changing any value.
  static Future<void> save() async {
    await _saveLocal();

    final doc = _doc;
    if (doc == null) return;
    try {
      await doc.set({
        'preferences': {
          'currency': currency.value,
          'budgetStyle': budgetStyle.value,
          'role': role.value,
          'language': language.value,
          'theme': theme.value,
        },
      }, SetOptions(merge: true));
    } catch (_) {}
  }

  static Future<void> _saveLocal() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, theme.value);
    await prefs.setString(_currencyKey, currency.value);
    await prefs.setString(_budgetStyleKey, budgetStyle.value);
    await prefs.setString(_roleKey, role.value);
    await prefs.setString(_languageKey, language.value);
  }

  /// Call on logout so the next user doesn't see the previous values.
  static void reset() {
    currency.value = 'MYR';
    budgetStyle.value = '50 / 30 / 20 Rule';
    role.value = 'Student';
    language.value = 'English';
    theme.value = 'Light';
    _saveLocal();
  }
}