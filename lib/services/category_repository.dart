import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/transaction_item.dart';
import '../models/tx_category.dart';

/// The user's categories (the ones shown when adding a transaction).
///
///   Guest      -> saved on this device
///   Logged in  -> saved in Firestore:  users / {id} / categories / {category id}
///
/// A new user starts with [defaults]. Onboarding adds more with
/// [addMissing]. The user can add, rename or delete any of them later.
///
/// If a guest customised the categories and then registers, they move to the
/// new account automatically (same idea as OnboardingRepository).
class CategoryRepository extends ChangeNotifier {
  CategoryRepository._() {
    _guestLoad = _loadGuest();
    FirebaseAuth.instance.authStateChanges().listen(_onUserChanged);
  }
  static final CategoryRepository instance = CategoryRepository._();

  static const String _guestKey = 'categories';

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  List<TxCategory> _guest = defaults();
  bool _guestCustomised = false; // true once something was saved on the device
  List<TxCategory> _cloud = [];
  bool _cloudReady = false;
  late final Future<void> _guestLoad;
  Future<void>? _cloudLoad;
  String? _loadedUid;

  bool get _loggedIn => FirebaseAuth.instance.currentUser != null;

  CollectionReference<Map<String, dynamic>> _col(String uid) =>
      _db.collection('users').doc(uid).collection('categories');

  // ----------------------------------------------------------------
  // READING
  // ----------------------------------------------------------------

  /// Every category of whoever is using the app now.
  List<TxCategory> get items =>
      List.unmodifiable(_loggedIn && _cloudReady ? _cloud : _guest);

  List<TxCategory> byType(TxType type) =>
      items.where((c) => c.type == type).toList();

  /// Just the names, for the pickers: namesOf(TxType.expense).
  List<String> namesOf(TxType type) => byType(type).map((c) => c.name).toList();

  TxCategory? find(String name, {TxType? type}) {
    final key = name.trim().toLowerCase();
    for (final c in items) {
      if (c.name.toLowerCase() == key && (type == null || c.type == type)) {
        return c;
      }
    }
    return null;
  }

  /// Emoji for a category name (works for old transactions too).
  String emojiFor(String name) => find(name)?.emoji ?? '📦';

  /// Guesses a category name from a note using the keywords.
  /// "Grab to campus" -> "Transport". Returns null when nothing matches.
  String? suggestName(String text, TxType type) {
    final lower = text.toLowerCase();
    String? best;
    var bestLength = 0;
    for (final c in byType(type)) {
      for (final k in c.keywords) {
        final key = k.toLowerCase().trim();
        if (key.isNotEmpty && key.length > bestLength && lower.contains(key)) {
          best = c.name;
          bestLength = key.length;
        }
      }
    }
    return best;
  }

  // ----------------------------------------------------------------
  // LOADING
  // ----------------------------------------------------------------

  /// Waits until the categories of the current user are loaded.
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
        final list = jsonDecode(text) as List;
        _guest = [
          for (final e in list)
            TxCategory.fromMap(
              Map<String, dynamic>.from(e as Map),
              id: (e)['id'] as String,
            ),
        ];
        _guestCustomised = true;
      }
    } catch (e) {
      debugPrint('Could not read categories from this device: $e');
    }
    notifyListeners();
  }

  void _onUserChanged(User? user) {
    _loadedUid = null;
    _cloudLoad = null;
    _cloud = [];
    _cloudReady = false;
    notifyListeners();
  }

  Future<void> _ensureCloudLoaded(String uid) {
    if (_loadedUid != uid || _cloudLoad == null) {
      _loadedUid = uid;
      _cloudReady = false;
      _cloudLoad = _loadCloud(uid);
    }
    return _cloudLoad!;
  }

  Future<void> _loadCloud(String uid) async {
    try {
      final snapshot = await _col(uid).get();

      if (snapshot.docs.isNotEmpty) {
        final docs = [...snapshot.docs]..sort((a, b) {
            final x = (a.data()['createdAt'] as num?) ?? 0;
            final y = (b.data()['createdAt'] as num?) ?? 0;
            return x.compareTo(y);
          });
        _cloud = [for (final d in docs) TxCategory.fromMap(d.data(), id: d.id)];
      } else {
        // New account: use the guest's categories if they customised them,
        // otherwise the defaults.
        final seed = _guestCustomised ? List.of(_guest) : defaults();
        final base = DateTime.now().microsecondsSinceEpoch;
        final batch = _db.batch();
        for (var i = 0; i < seed.length; i++) {
          batch.set(_col(uid).doc(seed[i].id), {
            ...seed[i].toMap(),
            'createdAt': base + i,
          });
        }
        await batch.commit();
        _cloud = seed;
        if (_guestCustomised) await _clearGuest();
      }
      _cloudReady = true;
    } catch (e) {
      debugPrint('Could not load categories: $e');
      _cloudLoad = null; // try again next time
    }
    notifyListeners();
  }

  Future<void> _clearGuest() async {
    _guest = defaults();
    _guestCustomised = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_guestKey);
  }

  // ----------------------------------------------------------------
  // CHANGING
  // ----------------------------------------------------------------

  /// Adds the categories whose name (for that type) does not exist yet.
  /// Used by onboarding. Returns how many were added.
  Future<int> addMissing(List<TxCategory> wanted) async {
    await _prepare();
    final list = _mutableList;
    final added = <TxCategory>[];

    for (final c in wanted) {
      final exists = list.any(
        (e) => e.type == c.type && e.name.toLowerCase() == c.name.toLowerCase(),
      );
      if (!exists) {
        list.add(c);
        added.add(c);
      }
    }
    if (added.isEmpty) return 0;

    notifyListeners();
    await _writeMany(added);
    return added.length;
  }

  Future<void> add(TxCategory category) async {
    await _prepare();
    _mutableList.add(category);
    notifyListeners();
    await _writeMany([category]);
  }

  /// Rename / change emoji / keywords. The id must already exist.
  Future<void> update(TxCategory category) async {
    await _prepare();
    final list = _mutableList;
    final i = list.indexWhere((c) => c.id == category.id);
    if (i < 0) return;
    list[i] = category;
    notifyListeners();
    await _writeMany([category], isNew: false);
  }

  Future<void> delete(String id) async {
    await _prepare();
    _mutableList.removeWhere((c) => c.id == id);
    notifyListeners();

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      await _saveGuest();
    } else {
      await _col(user.uid).doc(id).delete();
    }
  }

  /// Back to the starting categories.
  Future<void> resetToDefaults() async {
    await _prepare();
    final fresh = defaults();
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      _guest = fresh;
      notifyListeners();
      await _saveGuest();
      return;
    }

    final old = _cloud;
    _cloud = fresh;
    notifyListeners();
    final base = DateTime.now().microsecondsSinceEpoch;
    final batch = _db.batch();
    for (final c in old) {
      batch.delete(_col(user.uid).doc(c.id));
    }
    for (var i = 0; i < fresh.length; i++) {
      batch.set(_col(user.uid).doc(fresh[i].id), {
        ...fresh[i].toMap(),
        'createdAt': base + i,
      });
    }
    await batch.commit();
  }

  // ----------------------------------------------------------------
  // INTERNAL
  // ----------------------------------------------------------------

  List<TxCategory> get _mutableList => _loggedIn ? _cloud : _guest;

  Future<void> _prepare() async {
    await whenReady();
    if (_loggedIn && !_cloudReady) {
      throw Exception('Could not load your categories. Check your connection.');
    }
  }

  Future<void> _writeMany(List<TxCategory> changed, {bool isNew = true}) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      await _saveGuest();
      return;
    }

    final base = DateTime.now().microsecondsSinceEpoch;
    final batch = _db.batch();
    for (var i = 0; i < changed.length; i++) {
      batch.set(
        _col(user.uid).doc(changed[i].id),
        {
          ...changed[i].toMap(),
          if (isNew) 'createdAt': base + i,
        },
        SetOptions(merge: true),
      );
    }
    await batch.commit();
  }

  Future<void> _saveGuest() async {
    _guestCustomised = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _guestKey,
      jsonEncode([
        for (final c in _guest) {'id': c.id, ...c.toMap()},
      ]),
    );
  }

  // ----------------------------------------------------------------
  // STARTING CATEGORIES
  // ----------------------------------------------------------------

  /// What every new user starts with. Fixed ids, so they never duplicate.
  static List<TxCategory> defaults() {
    TxCategory e(String slug, String name, String emoji, List<String> kw) =>
        TxCategory(
          id: 'default_$slug',
          name: name,
          type: TxType.expense,
          emoji: emoji,
          keywords: kw,
        );
    TxCategory i(String slug, String name, String emoji, List<String> kw) =>
        TxCategory(
          id: 'default_in_$slug',
          name: name,
          type: TxType.income,
          emoji: emoji,
          keywords: kw,
        );

    return [
      e('food', 'Food', '🍜', [
        'food', 'lunch', 'dinner', 'breakfast', 'cafe', 'restaurant',
        'grocer', 'mamak', 'kopitiam', 'starbucks', 'coffee',
      ]),
      e('transport', 'Transport', '🚌', [
        'grab', 'petrol', 'parking', 'toll', 'bus', 'mrt', 'lrt', 'train',
        'fuel', 'touch n go', 'tng',
      ]),
      e('shopping', 'Shopping', '🛍️', [
        'shopee', 'lazada', 'alibaba', 'mall', 'clothes', 'shoes',
      ]),
      e('entertainment', 'Entertainment', '🎬', [
        'movie', 'cinema', 'netflix', 'spotify', 'game', 'concert',
      ]),
      e('bills', 'Bills', '💡', [
        'electric', 'water bill', 'internet', 'wifi', 'bill', 'utilities',
      ]),
      e('health', 'Health', '💊', [
        'clinic', 'pharmacy', 'doctor', 'medicine', 'hospital', 'dental',
      ]),
      e('personal', 'Personal Care', '💇', [
        'salon', 'haircut', 'skincare', 'barber',
      ]),
      e('other', 'Other', '📦', []),
      i('salary', 'Salary', '💰', ['salary', 'payroll']),
      i('allowance', 'Allowance', '🎒', ['allowance', 'pocket money']),
      i('gift', 'Gift', '🎁', ['gift', 'angpao', 'duit raya']),
      i('other', 'Other', '💵', []),
    ];
  }
}
