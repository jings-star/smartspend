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

/// One category (name + icon). Used by the Category page AND every
/// screen that lets the user pick a category.
class CategoryDef {
  String name;
  IconData icon;

  /// Optional emoji (the categories added by onboarding have one). It is
  /// shown on transaction tiles where the app has no built-in emoji.
  String? emoji;

  /// true  = came with the app for the user's type (changes with the type)
  /// false = made or edited by the user (always kept)
  bool preset;

  CategoryDef(this.name, this.icon, {this.emoji, this.preset = false});
}

/// The single shared list of categories.
/// Category page edits it; Add / Quick add / Edit / Filter only read it;
/// onboarding adds the starter categories with [addMissing].
///
/// Saved automatically:
///   Guest      -> on this device
///   Logged in  -> Firestore:  users / {id} / meta / categories
///
/// A guest who customised the categories and then registers keeps them
/// (they are moved to the new account).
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

  /// Starting categories for each user type. A student and a working adult
  /// do not spend or earn the same way, so each starts with a different list.
  /// (Onboarding then adds the extras: Tuition & Fees, Rent, the income
  /// types the user picked, and so on.)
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

  /// Emoji shown for a category that has none saved (the starter lists).
  static const Map<String, String> _defaultEmoji = {
    'Food': '🍜', 'Shopping': '🛍️', 'Transport': '🚌', 'Bills': '🧾',
    'Personal Care': '🧴', 'Entertainment': '🎬', 'Health': '💊',
    'Education': '🎓', 'Groceries': '🛒', 'Salary': '💰',
    'Allowance': '🎒', 'Gift': '🎁', 'Other': '📦',
  };

  /// Words that point to a category (used by Quick add when the server gives
  /// no answer). A category's own name also counts as a keyword.
  static const Map<String, List<String>> _keywords = {
    'Food': ['food', 'lunch', 'dinner', 'breakfast', 'cafe', 'coffee',
      'restaurant', 'mamak', 'kopitiam', 'starbucks', 'mcd', 'kfc', 'pizza',
      'nasi', 'boba', 'bubble tea', 'grabfood', 'foodpanda'],
    'Groceries': ['grocery', 'groceries', 'supermarket', 'tesco', 'lotus',
      'aeon', 'mydin', '99 speedmart', 'market'],
    'Transport': ['grab', 'petrol', 'parking', 'toll', 'bus', 'mrt', 'lrt',
      'train', 'fuel', 'touch n go', 'tng', 'taxi', 'uber', 'ktm'],
    'Shopping': ['shopee', 'lazada', 'mall', 'clothes', 'shoes', 'zalora',
      'uniqlo'],
    'Entertainment': ['movie', 'cinema', 'netflix', 'spotify', 'game',
      'concert', 'steam', 'tgv', 'gsc'],
    'Bills': ['electric', 'tnb', 'water bill', 'syabas', 'internet', 'wifi',
      'unifi', 'bill', 'utilities', 'bank', 'maxis', 'celcom', 'digi',
      'astro'],
    'Health': ['clinic', 'pharmacy', 'doctor', 'medicine', 'hospital',
      'dental'],
    'Personal Care': ['salon', 'haircut', 'skincare', 'barber', 'watsons'],
    'Education': ['tuition', 'school', 'college', 'university', 'book',
      'stationery', 'course', 'exam'],
    'Tuition & Fees': ['tuition', 'semester', 'university', 'college', 'fees'],
    'Books & Supplies': ['book', 'stationery', 'supplies', 'printing'],
    'Phone & Data': ['top up', 'topup', 'data plan', 'prepaid'],
    'Rent': ['rent', 'landlord', 'mortgage'],
    'Insurance': ['insurance', 'takaful', 'premium'],
    'Loan Repayment': ['loan', 'instalment', 'installment', 'ptptn'],
    'Tax': ['tax', 'lhdn', 'zakat'],
    'Family Support': ['parents', 'family', 'support'],
    'Salary': ['salary', 'payroll', 'gaji'],
    'Allowance': ['allowance', 'pocket money'],
    'Gift': ['gift', 'angpao', 'duit raya'],
    'Part-time job': ['part time', 'wage', 'shift'],
    'Scholarship': ['scholarship', 'bursary', 'stipend'],
    'Study loan': ['ptptn', 'study loan'],
    'Freelance': ['freelance', 'commission', 'gig'],
    'Bonus': ['bonus', 'incentive'],
    'Business': ['business', 'sales', 'client'],
    'Investment': ['dividend', 'interest', 'stock'],
  };

  /// Guesses a category from free text ("grab 12" -> Transport) using only
  /// the categories the user has. Returns null when nothing matches.
  String? suggestFromKeywords(String text, bool expense) {
    final lower = text.toLowerCase();
    String? best;
    var bestLength = 0;
    for (final c in _list(expense)) {
      final words = <String>[
        c.name.toLowerCase(),
        ...?_keywords[c.name],
      ];
      for (final w in words) {
        if (w.length <= bestLength) continue;
        final found = RegExp(
          '(?<![a-z0-9])${RegExp.escape(w)}(?![a-z0-9])',
        ).hasMatch(lower);
        if (found) {
          best = c.name;
          bestLength = w.length;
        }
      }
    }
    return best;
  }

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

  /// Names of every preset the app has ever created. Used for categories
  /// saved before the "preset" flag existed.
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

  // ---------------------------------------------------------------
  // Icons that can be saved. Every icon the app uses for a category must
  // be in this list, so it can be found again from its code.
  // ---------------------------------------------------------------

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

  /// Keeps the emoji of the categories added by onboarding available to
  /// TransactionItem.emoji (transaction tiles) after every change.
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

  /// Full objects (for the Category page).
  List<CategoryDef> list(bool expense) => List.unmodifiable(_list(expense));

  /// Just the names (for pickers and filters).
  List<String> names(bool expense) =>
      _list(expense).map((c) => c.name).toList();

  /// Every name, expense + income.
  List<String> get allNames => [...names(true), ...names(false)];

  IconData iconFor(String name) {
    for (final c in [..._expense, ..._income]) {
      if (c.name == name) return c.icon;
    }
    return Icons.sell_outlined;
  }

  /// Emoji for a category: the one the user chose, else a default for the
  /// starter names, else a generic tag.
  String emojiFor(String name) {
    for (final c in [..._expense, ..._income]) {
      if (c.name == name && c.emoji != null) return c.emoji!;
    }
    return _defaultEmoji[name] ?? kCategoryEmoji[name] ?? '🏷️';
  }

  // ---------------------------------------------------------------
  // Changing
  // ---------------------------------------------------------------

  /// "  groceries  " -> "Groceries". Only the first letter changes, so
  /// "Part-time job" and "H&M" stay as typed.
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
    c.preset = false; // edited by the user, so it is theirs now
    notifyListeners();
    unawaited(_persist());
  }

  void remove(bool expense, CategoryDef c) {
    _list(expense).remove(c);
    notifyListeners();
    unawaited(_persist());
  }

  /// Names used by saved transactions and recurring items (so we never make
  /// them lose their category).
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

  /// Sets the PRESET categories for a user type (Student / Working Adult).
  ///
  ///  - old presets are replaced by the presets of [role] (+ [extras]);
  ///  - categories the user added or edited are always kept;
  ///  - an old preset that saved transactions still use is kept (as the
  ///    user's own) so those transactions do not lose their category.
  Future<void> applyRole(String role,
      {List<TxCategory> extras = const []}) async {
    await _loading; // make sure this user's categories are loaded first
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
          continue; // the new preset list has it too
        } else if (used.contains(c.name)) {
          c.preset = false; // still in use: keep it as the user's own
          kept.add(c);
        } // else: an old preset nobody uses, so drop it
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

  /// Like [applyRole], but only for an account that was never set up for a
  /// type (existing users). Does nothing if it was already done.
  Future<void> ensureRole(String role,
      {List<TxCategory> extras = const []}) async {
    await _loading;
    if (_presetRole != null) return;
    await applyRole(role, extras: extras);
  }

  /// Adds the starter categories chosen in onboarding. Names that already
  /// exist are skipped. Returns how many were added.
  Future<int> addMissing(List<TxCategory> wanted) async {
    await _loading; // make sure this user's categories are loaded first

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
  int _loadId = 0; // ignores the answer of an out-of-date load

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
          // The guest customised the categories: move them to the account.
          _apply(jsonDecode(text) as Map<String, dynamic>);
          await _doc(uid).set(_toMap());
          await prefs.remove(_localKey);
        } else {
          _setDefaults();
        }
      }
    } catch (e) {
      debugPrint('Could not load categories: $e'); // offline: keep what we have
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