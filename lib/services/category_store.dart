import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/transaction_item.dart';
import '../models/tx_category.dart';
import 'recurring_store.dart';
import 'transaction_repository.dart';


class CategoryDef {
  String name;
  IconData icon;

  String? emoji;


  bool preset;

  CategoryDef(this.name, this.icon, {this.emoji, this.preset = false});
}


class CategoryStore extends ChangeNotifier {
  CategoryStore._() {
    FirebaseAuth.instance.authStateChanges().listen(_onUserChanged);
  }
  static final CategoryStore instance = CategoryStore._();

  static const String _localKey = 'smartspend_categories_v2';

  // ---------------------------------------------------------------
  // Starting lists (names match what the rest of the app and the AI
  // server already use)
  // ---------------------------------------------------------------

  static List<CategoryDef> _defaultExpense() => [
        CategoryDef('Food', Icons.lunch_dining, preset: true),
        CategoryDef('Shopping', Icons.shopping_bag, preset: true),
        CategoryDef('Transport', Icons.directions_bus, preset: true),
        CategoryDef('Bills', Icons.receipt_long, preset: true),
        CategoryDef('Personal Care', Icons.spa_outlined, preset: true),
        CategoryDef('Entertainment', Icons.movie, preset: true),
        CategoryDef('Health', Icons.medication_outlined, preset: true),
        CategoryDef('Education', Icons.school_outlined, preset: true),
        CategoryDef('Groceries', Icons.local_grocery_store_outlined, preset: true),
        CategoryDef('Other', Icons.more_horiz, preset: true),
      ];

  static List<CategoryDef> _defaultIncome() => [
        CategoryDef('Salary', Icons.work, preset: true),
        CategoryDef('Allowance', Icons.account_balance_wallet, preset: true),
        CategoryDef('Gift', Icons.card_giftcard, preset: true),
        CategoryDef('Other', Icons.more_horiz, preset: true),
      ];


  static List<CategoryDef> _starterExpense(String role) => role == 'Student'
      ? [
          CategoryDef('Food', Icons.lunch_dining, preset: true),
          CategoryDef('Groceries', Icons.local_grocery_store_outlined, preset: true),
          CategoryDef('Transport', Icons.directions_bus, preset: true),
          CategoryDef('Education', Icons.school_outlined, preset: true),
          CategoryDef('Shopping', Icons.shopping_bag, preset: true),
          CategoryDef('Entertainment', Icons.movie, preset: true),
          CategoryDef('Personal Care', Icons.spa_outlined, preset: true),
          CategoryDef('Health', Icons.medication_outlined, preset: true),
          CategoryDef('Bills', Icons.receipt_long, preset: true),
          CategoryDef('Other', Icons.more_horiz, preset: true),
        ]
      : [
          CategoryDef('Food', Icons.lunch_dining, preset: true),
          CategoryDef('Groceries', Icons.local_grocery_store_outlined, preset: true),
          CategoryDef('Transport', Icons.directions_bus, preset: true),
          CategoryDef('Bills', Icons.receipt_long, preset: true),
          CategoryDef('Shopping', Icons.shopping_bag, preset: true),
          CategoryDef('Entertainment', Icons.movie, preset: true),
          CategoryDef('Personal Care', Icons.spa_outlined, preset: true),
          CategoryDef('Health', Icons.medication_outlined, preset: true),
          CategoryDef('Other', Icons.more_horiz, preset: true),
        ];

  static List<CategoryDef> _starterIncome(String role) => role == 'Student'
      ? [
          CategoryDef('Allowance', Icons.account_balance_wallet, preset: true),
          CategoryDef('Gift', Icons.card_giftcard, preset: true),
          CategoryDef('Other', Icons.more_horiz, preset: true),
        ]
      : [
          CategoryDef('Salary', Icons.work, preset: true),
          CategoryDef('Gift', Icons.card_giftcard, preset: true),
          CategoryDef('Other', Icons.more_horiz, preset: true),
        ];

  static const Map<String, String> _defaultEmoji = {
    'Food': '🍜', 'Shopping': '🛍️', 'Transport': '🚌', 'Bills': '🧾',
    'Personal Care': '🧴', 'Entertainment': '🎬', 'Health': '💊',
    'Education': '🎓', 'Groceries': '🛒', 'Salary': '💰',
    'Allowance': '🎒', 'Gift': '🎁', 'Other': '📦',
  };

  /// Adds the category if the user does not have it (used for "Other").
  void ensureCategory(bool expense, String name, String emoji) {
    if (_list(expense).any((c) => c.name.toLowerCase() == name.toLowerCase())) {
      return;
    }
    _list(expense).add(
      CategoryDef(name, Icons.more_horiz, emoji: emoji, preset: true),
    );
    notifyListeners();
    unawaited(_persist());
  }


  static const Set<String> _presetNames = {
    'Food', 'Shopping', 'Transport', 'Bills', 'Personal Care',
    'Entertainment', 'Health', 'Education', 'Groceries', 'Salary',
    'Allowance', 'Gift', 'Other', 'Part-time job', 'Scholarship',
    'Study loan', 'Freelance', 'Bonus', 'Business', 'Investment',
    'Tuition & Fees', 'Books & Supplies', 'Phone & Data', 'Rent',
    'Insurance', 'Loan Repayment', 'Tax', 'Family Support',
  };

  /// The user type the preset categories were last set for (null = never).
  String? _presetRole;
  String? get presetRole => _presetRole;

  final List<CategoryDef> _expense = _defaultExpense();
  final List<CategoryDef> _income = _defaultIncome();



  static const List<IconData> _palette = <IconData>[
    // the Category page picker
    Icons.restaurant, Icons.local_cafe, Icons.shopping_bag,
    Icons.directions_bus, Icons.movie, Icons.home, Icons.work, Icons.store,
    Icons.pets, Icons.favorite, Icons.school, Icons.flight, Icons.savings,
    Icons.fitness_center, Icons.medical_services, Icons.phone_android,
    Icons.electric_bolt, Icons.card_giftcard, Icons.trending_up,
    Icons.account_balance_wallet, Icons.sports_esports, Icons.directions_car,
    Icons.child_care, Icons.more_horiz,
    // the starting lists
    Icons.lunch_dining, Icons.receipt_long, Icons.spa_outlined,
    Icons.medication_outlined, Icons.school_outlined,
    Icons.local_grocery_store_outlined, Icons.sell_outlined,
    // the onboarding categories
    Icons.account_balance, Icons.laptop_mac, Icons.menu_book,
    Icons.shield_outlined, Icons.family_restroom,
  ];

  static final Map<int, IconData> _iconByCode = {
    for (final i in _palette) i.codePoint: i,
  };

  static IconData _iconFromCode(int? code) =>
      _iconByCode[code] ?? Icons.sell_outlined;

  /// Icon for a category added by onboarding.
  static IconData _iconForPreset(String name, bool expense) {
    switch (name) {
      case 'Allowance':
        return Icons.account_balance_wallet;
      case 'Part-time job':
        return Icons.work;
      case 'Scholarship':
        return Icons.school;
      case 'Study loan':
        return Icons.account_balance;
      case 'Freelance':
        return Icons.laptop_mac;
      case 'Salary':
        return Icons.work;
      case 'Bonus':
        return Icons.card_giftcard;
      case 'Business':
        return Icons.store;
      case 'Investment':
        return Icons.trending_up;
      case 'Tuition & Fees':
        return Icons.school;
      case 'Books & Supplies':
        return Icons.menu_book;
      case 'Phone & Data':
        return Icons.phone_android;
      case 'Rent':
        return Icons.home;
      case 'Insurance':
        return Icons.shield_outlined;
      case 'Loan Repayment':
        return Icons.account_balance;
      case 'Tax':
        return Icons.receipt_long;
      case 'Family Support':
        return Icons.family_restroom;
      default:
        return Icons.sell_outlined;
    }
  }


  @override
  void notifyListeners() {
    kExtraCategoryEmoji
      ..clear()
      ..addAll({
        for (final c in [..._expense, ..._income]) c.name: emojiFor(c.name),
      });
    super.notifyListeners();
  }

  // ---------------------------------------------------------------
  // Reading (same as before)
  // ---------------------------------------------------------------

  List<CategoryDef> _list(bool expense) => expense ? _expense : _income;

  List<CategoryDef> list(bool expense) => List.unmodifiable(_list(expense));

  List<String> names(bool expense) =>
      _list(expense).map((c) => c.name).toList();

  List<String> get allNames => [...names(true), ...names(false)];

  IconData iconFor(String name) {
    for (final c in [..._expense, ..._income]) {
      if (c.name == name) return c.icon;
    }
    return Icons.sell_outlined;
  }


  String emojiFor(String name) {
    for (final c in [..._expense, ..._income]) {
      if (c.name == name && c.emoji != null) return c.emoji!;
    }
    return _defaultEmoji[name] ?? kCategoryEmoji[name] ?? '🏷️';
  }

  // ---------------------------------------------------------------
  // Changing
  // ---------------------------------------------------------------


  static String tidyName(String input) {
    final t = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (t.isEmpty) return t;
    return t[0].toUpperCase() + t.substring(1);
  }

  void add(bool expense, String name, String emoji) {
    _list(expense).add(
      CategoryDef(tidyName(name), Icons.sell_outlined, emoji: emoji),
    );
    notifyListeners();
    unawaited(_persist());
  }

  void update(CategoryDef c, String name, String emoji) {
    c.name = tidyName(name);
    c.emoji = emoji;
    c.preset = false;
    notifyListeners();
    unawaited(_persist());
  }

  void remove(bool expense, CategoryDef c) {
    _list(expense).remove(c);
    notifyListeners();
    unawaited(_persist());
  }


  Future<Set<String>> _usedNames() async {
    final used = <String>{
      for (final t in TransactionRepository.instance.items) t.category,
      for (final r in RecurringStore.instance.items) r.category,
    };
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final snap = await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .collection('transactions')
            .get();
        for (final d in snap.docs) {
          final name = d.data()['category'];
          if (name is String) used.add(name);
        }
      } catch (_) {}
    }
    return used;
  }


  Future<void> applyRole(String role,
      {List<TxCategory> extras = const []}) async {
    await _loading;
    final used = await _usedNames();

    void swap(List<CategoryDef> list, List<CategoryDef> starter,
        List<TxCategory> more, bool expense) {
      final fresh = <CategoryDef>[
        ...starter,
        for (final c in more)
          CategoryDef(c.name, _iconForPreset(c.name, expense),
              emoji: c.emoji, preset: true),
      ];
      final wanted = {for (final c in fresh) c.name.toLowerCase()};

      final kept = <CategoryDef>[];
      for (final c in list) {
        if (!c.preset) {
          kept.add(c); // the user's own
        } else if (wanted.contains(c.name.toLowerCase())) {
          continue;
        } else if (used.contains(c.name)) {
          c.preset = false;
          kept.add(c);
        }
      }

      final taken = {for (final c in kept) c.name.toLowerCase()};
      list
        ..clear()
        ..addAll([
          for (final c in fresh)
            if (taken.add(c.name.toLowerCase())) c,
          ...kept,
        ]);
    }

    swap(_expense, _starterExpense(role),
        extras.where((c) => c.type == TxType.expense).toList(), true);
    swap(_income, _starterIncome(role),
        extras.where((c) => c.type == TxType.income).toList(), false);

    _presetRole = role;
    notifyListeners();
    await _persist();
  }

  Future<void> ensureRole(String role,
      {List<TxCategory> extras = const []}) async {
    await _loading;
    if (_presetRole != null) return;
    await applyRole(role, extras: extras);
  }


  Future<int> addMissing(List<TxCategory> wanted) async {
    await _loading;

    var added = 0;
    for (final c in wanted) {
      final expense = c.type == TxType.expense;
      final exists = _list(expense).any(
        (e) => e.name.toLowerCase() == c.name.toLowerCase(),
      );
      if (exists) continue;
      _list(expense).add(
        CategoryDef(c.name, _iconForPreset(c.name, expense),
            emoji: c.emoji, preset: true),
      );
      added++;
    }

    if (added > 0) {
      notifyListeners();
      await _persist();
    }
    return added;
  }

  // ---------------------------------------------------------------
  // Loading and saving
  // ---------------------------------------------------------------

  Future<void> _loading = Future.value();
  int _loadId = 0;

  void _onUserChanged(User? user) {
    _loading = user == null ? _loadLocal() : _loadCloud(user.uid);
  }

  DocumentReference<Map<String, dynamic>> _doc(String uid) => FirebaseFirestore
      .instance
      .collection('users')
      .doc(uid)
      .collection('meta')
      .doc('categories');

  Future<void> _loadLocal() async {
    final id = ++_loadId;
    try {
      final prefs = await SharedPreferences.getInstance();
      final text = prefs.getString(_localKey);
      if (id != _loadId) return;
      if (text == null) {
        _setDefaults();
      } else {
        _apply(jsonDecode(text) as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint('Could not read categories from this device: $e');
      _setDefaults();
    }
    notifyListeners();
  }

  Future<void> _loadCloud(String uid) async {
    final id = ++_loadId;
    try {
      final snapshot = await _doc(uid).get();
      if (id != _loadId) return;
      final data = snapshot.data();

      if (snapshot.exists && data != null) {
        _apply(data);
      } else {
        final prefs = await SharedPreferences.getInstance();
        final text = prefs.getString(_localKey);
        if (text != null) {
          _apply(jsonDecode(text) as Map<String, dynamic>);
          await _doc(uid).set(_toMap());
          await prefs.remove(_localKey);
        } else {
          _setDefaults();
        }
      }
    } catch (e) {
      debugPrint('Could not load categories: $e');
    }
    notifyListeners();
  }

  void _setDefaults() {
    _presetRole = null;
    _expense
      ..clear()
      ..addAll(_defaultExpense());
    _income
      ..clear()
      ..addAll(_defaultIncome());
  }

  void _apply(Map<String, dynamic> data) {
    _presetRole = data['presetRole'] as String?;
    CategoryDef one(Object? raw) {
      final e = Map<String, dynamic>.from(raw as Map);
      return CategoryDef(
        e['name'] as String,
        _iconFromCode((e['icon'] as num?)?.toInt()),
        emoji: e['emoji'] as String?,
        preset: e['preset'] as bool? ?? _presetNames.contains(e['name']),
      );
    }

    List<CategoryDef> read(Object? raw) => [
          for (final e in (raw as List? ?? const [])) one(e),
        ];

    _expense
      ..clear()
      ..addAll(
        data['expense'] == null ? _defaultExpense() : read(data['expense']),
      );
    _income
      ..clear()
      ..addAll(
        data['income'] == null ? _defaultIncome() : read(data['income']),
      );
  }

  Map<String, dynamic> _toMap() {
    List<Map<String, dynamic>> write(List<CategoryDef> list) => [
          for (final c in list)
            {
              'name': c.name,
              'icon': c.icon.codePoint,
              if (c.emoji != null) 'emoji': c.emoji,
              'preset': c.preset,
            },
        ];
    return {
      'expense': write(_expense),
      'income': write(_income),
      if (_presetRole != null) 'presetRole': _presetRole,
    };
  }

  Future<void> _persist() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_localKey, jsonEncode(_toMap()));
      } else {
        await _doc(user.uid).set(_toMap());
      }
    } catch (e) {
      debugPrint('Could not save categories: $e');
    }
  }
}