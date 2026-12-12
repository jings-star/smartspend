import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/payment_method.dart';
import '../models/payment_transaction.dart';
import '../models/transaction_item.dart';
import 'transaction_repository.dart';


class PaymentRepository extends ChangeNotifier {
  PaymentRepository._() {
    FirebaseAuth.instance.authStateChanges().listen(_onUserChanged);

    TransactionRepository.instance.addListener(notifyListeners);
  }
  static final PaymentRepository instance = PaymentRepository._();

  static const String _collectionName = 'payment_methods';


  static const List<PaymentMethod> _presets = [
    PaymentMethod(
      id: '0001_ewallet',
      type: PaymentType.ewallet,
      title: 'E-wallet',
      isDefault: true,
    ),
    PaymentMethod(id: '0002_cash', type: PaymentType.cash, title: 'Cash'),
    PaymentMethod(id: '0003_card', type: PaymentType.card, title: 'Card'),
    PaymentMethod(
      id: '0004_bank',
      type: PaymentType.bank,
      title: 'Bank transfer',
    ),
  ];

  static List<PaymentMethod> presets() => List.of(_presets);

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final List<PaymentMethod> _guestMethods = List.of(_presets); // logged out
  List<PaymentMethod> _methods = []; // logged in
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  Future<void> _setup = Future.value();

  bool get _loggedIn => FirebaseAuth.instance.currentUser != null;

  String get _userId {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please log in first.');
    return user.uid;
  }

  /// The drawer that belongs to one user.
  CollectionReference<Map<String, dynamic>> _collectionFor(String uid) {
    return _db.collection('users').doc(uid).collection(_collectionName);
  }

  /// The drawer of the person who is logged in right now.
  CollectionReference<Map<String, dynamic>> get _collection =>
      _collectionFor(_userId);

  /// The raw list of whoever is using the app right now (no counts yet).
  List<PaymentMethod> get _list => _loggedIn ? _methods : _guestMethods;

  /// Everything we save for one payment method:
  /// the fields from toMap(), plus the two keys from your database table.
  Map<String, dynamic> _dataToSave(PaymentMethod method, bool isDefault) {
    return {
      ...method.toMap(),
      'payMethodID': method.id, // PK in your table
      'userID': _userId, // FK in your table (Users.userID)
      'isDefault': isDefault,
    };
  }

  // ----------------------------------------------------------------
  // READ  (live: the screen updates by itself when the data changes)
  // ----------------------------------------------------------------

  /// The methods, each with its transaction count and total for THIS MONTH.
  List<PaymentMethod> get methods {
    final stats = _monthStats();
    return List.unmodifiable([
      for (final m in _list)
        m.copyWith(
          transactionCount: stats[m.id]?.count ?? 0,
          totalAmount: stats[m.id]?.total ?? 0,
        ),
    ]);
  }

  PaymentMethod? byId(String id) {
    for (final method in methods) {
      if (method.id == id) return method;
    }
    return null;
  }

  /// The method that should be pre-selected on the transaction screens.
  PaymentMethod? get defaultMethod {
    final all = _list;
    for (final m in all) {
      if (m.isDefault) return m;
    }
    return all.isEmpty ? null : all.first;
  }

  void _onUserChanged(User? user) {
    _subscription?.cancel();
    _subscription = null;
    _methods = [];
    notifyListeners();

    if (user == null) return; // logged out: the guest list is used again

    // .snapshots() = "tell me now, and tell me again every time it changes".
    _subscription = _collectionFor(user.uid).snapshots().listen(
      (snapshot) {
        _methods = snapshot.docs
            .map((doc) => PaymentMethod.fromMap(doc.id, doc.data()))
            .toList();
        notifyListeners();
      },
      onError: (Object error) => debugPrint('Firestore read error: $error'),
    );

    _setup = _addPresetsOnce(user.uid);
  }

  /// Gives a brand-new account the 4 preset methods. It only ever does this
  /// once (it writes a flag on the user's document), so if the user deletes
  /// a preset it does not come back.
  Future<void> _addPresetsOnce(String uid) async {
    try {
      final userRef = _db.collection('users').doc(uid);
      final userDoc = await userRef.get();
      if (userDoc.data()?['paymentPresetsSeeded'] == true) return;

      // An account that already has methods keeps exactly what it has.
      final existing = await _collectionFor(uid).limit(1).get();

      final batch = _db.batch();
      if (existing.docs.isEmpty) {
        for (final preset in _presets) {
          batch.set(_collectionFor(uid).doc(preset.id), {
            ...preset.toMap(),
            'payMethodID': preset.id,
            'userID': uid,
          });
        }
      }
      batch.set(
        userRef,
        {'paymentPresetsSeeded': true},
        SetOptions(merge: true),
      );
      await batch.commit();
    } catch (error) {
      // Not fatal: it simply tries again the next time the user logs in.
      debugPrint('Payment presets error: $error');
    }
  }

  /// Ids look like 0001, 0002, 0003 ... (4 digits, next free number).
  /// The presets ('0001_ewallet' ...) count as 1 to 4. Ids already used by
  /// saved transactions are skipped too, so a deleted method's number is
  /// never given to a new method (that would mix up old transactions).
  String newId() => _nextId([
        for (final m in _list) m.id,
        for (final t in TransactionRepository.instance.items)
          if (t.paymentMethodId != null) t.paymentMethodId!,
      ]);

  static String _nextId(Iterable<String> used) {
    var max = 0;
    for (final id in used) {
      // '0007' or '0007_cash' count; old 16-digit time ids are ignored.
      final m = RegExp(r'^(\d{1,4})(?:_|$)').firstMatch(id);
      if (m == null) continue;
      final n = int.parse(m.group(1)!);
      if (n > max) max = n;
    }
    return (max + 1).toString().padLeft(4, '0');
  }

  // ----------------------------------------------------------------
  // LINK TO TRANSACTIONS
  // ----------------------------------------------------------------

  /// Finds the payment method a transaction belongs to.
  ///
  ///  1. New transactions carry the method's id, so this is exact.
  ///  2. Old transactions only have a name ("Cash", "E-wallet"...). They are
  ///     matched by name, then by type, so they still show up under a method.
  ///  3. A method that was deleted gives null (the saved name is shown).
  PaymentMethod? resolve({String? id, required String name}) {
    final all = _list;

    if (id != null && id.isNotEmpty) {
      for (final m in all) {
        if (m.id == id) return m;
      }
      return null;
    }

    final wanted = name.trim().toLowerCase();
    if (wanted.isEmpty) return null;

    for (final m in all) {
      if (m.title.toLowerCase() == wanted) return m;
    }

    final type = _legacyType(wanted);
    if (type == null) return null;
    PaymentMethod? first;
    for (final m in all) {
      if (m.type != type) continue;
      if (m.isDefault) return m;
      first ??= m;
    }
    return first;
  }

  static PaymentType? _legacyType(String lowerName) => switch (lowerName) {
        'e-wallet' => PaymentType.ewallet,
        'cash' => PaymentType.cash,
        'card' => PaymentType.card,
        'bank transfer' => PaymentType.bank,
        _ => null,
      };

  PaymentMethod? resolveItem(TransactionItem t) =>
      resolve(id: t.paymentMethodId, name: t.paymentMethod);

  /// The name to SHOW for a transaction: the method's current name, or the
  /// name saved with the transaction if that method no longer exists.
  String nameFor(TransactionItem t) {
    final method = resolveItem(t);
    if (method != null) return method.title;
    return t.paymentMethod.isEmpty ? 'Not set' : t.paymentMethod;
  }

  /// A key for filtering: the method id, or the saved name if unlinked.
  String keyFor(TransactionItem t) =>
      resolveItem(t)?.id ?? 'name:${t.paymentMethod}';

  /// Bank = money coming IN (income). Every other method = money going OUT.
  bool _countsFor(PaymentMethod method, TransactionItem t) =>
      (t.type == TxType.income) == method.isIncome;

  Map<String, _MonthStat> _monthStats() {
    final now = DateTime.now();
    final stats = <String, _MonthStat>{};
    for (final t in TransactionRepository.instance.items) {
      if (t.date.year != now.year || t.date.month != now.month) continue;
      final method = resolveItem(t);
      if (method == null || !_countsFor(method, t)) continue;
      final stat = stats.putIfAbsent(method.id, () => _MonthStat());
      stat.count++;
      stat.total += t.amount;
    }
    return stats;
  }

  /// The real transactions of one method (newest first) for its detail page.
  List<PaymentTransaction> transactionsFor(String methodId) {
    PaymentMethod? method;
    for (final m in _list) {
      if (m.id == methodId) method = m;
    }
    if (method == null) return const [];

    final out = <PaymentTransaction>[];
    for (final t in TransactionRepository.instance.items) {
      if (resolveItem(t)?.id != methodId || !_countsFor(method, t)) continue;
      out.add(
        PaymentTransaction(
          id: t.id,
          methodId: methodId,
          title: t.title,
          amount: t.amount,
          date: t.date,
          isIncome: t.type == TxType.income,
        ),
      );
    }
    out.sort((a, b) => b.date.compareTo(a.date));
    return out.take(50).toList();
  }

  // ----------------------------------------------------------------
  // CREATE
  // ----------------------------------------------------------------

  Future<void> add(PaymentMethod method) async {
    final others = _list.where((m) => m.id != method.id).toList();
    // The first method is always the default.
    final isDefault = method.isDefault || others.isEmpty;

    if (!_loggedIn) {
      _guestWrite(method, isDefault);
      return;
    }

    // A batch = several changes saved together, all or nothing.
    final batch = _db.batch();
    if (isDefault) {
      for (final other in others.where((m) => m.isDefault)) {
        batch.update(_collection.doc(other.id), {'isDefault': false});
      }
    }
    batch.set(_collection.doc(method.id), _dataToSave(method, isDefault));
    await batch.commit();
  }

  // ----------------------------------------------------------------
  // UPDATE
  // ----------------------------------------------------------------

  Future<void> update(PaymentMethod method) async {
    final others = _list.where((m) => m.id != method.id).toList();
    final isDefault = method.isDefault || others.isEmpty;

    if (!_loggedIn) {
      _guestWrite(method, isDefault);
      return;
    }

    final batch = _db.batch();
    if (isDefault) {
      for (final other in others.where((m) => m.isDefault)) {
        batch.update(_collection.doc(other.id), {'isDefault': false});
      }
    } else if (!others.any((m) => m.isDefault)) {
      // Nobody would be the default anymore, so pick the first one.
      batch.update(_collection.doc(others.first.id), {'isDefault': true});
    }
    batch.set(_collection.doc(method.id), _dataToSave(method, isDefault));
    await batch.commit();
  }

  // ----------------------------------------------------------------
  // DELETE
  // ----------------------------------------------------------------

  /// Normal delete (used by the bin button in the edit form).
  Future<void> delete(String id) {
    if (!_loggedIn) {
      _guestMethods.removeWhere((m) => m.id == id);
      _ensureGuestDefault();
      notifyListeners();
      return Future.value();
    }
    final wasDefault = _byRawId(id)?.isDefault ?? false;
    return _deleteDocument(id, wasDefault);
  }

  /// Swipe-to-delete: disappears from the screen RIGHT AWAY, is deleted in
  /// Firebase in the background, and returns what it removed for Undo.
  ({PaymentMethod method, int index})? removeForUndo(String id) {
    final list = _list;
    final index = list.indexWhere((m) => m.id == id);
    if (index == -1) return null;

    final method = list.removeAt(index);

    if (!_loggedIn) {
      _ensureGuestDefault();
      notifyListeners();
      return (method: method, index: index);
    }

    notifyListeners();
    unawaited(
      _deleteDocument(method.id, method.isDefault).catchError(
        (Object error) => debugPrint('Firestore delete error: $error'),
      ),
    );
    return (method: method, index: index);
  }

  /// UNDO for [removeForUndo]: show it again and save it again.
  void restore(PaymentMethod method, int index) {
    final list = _list;
    final position = index > list.length ? list.length : index;
    list.insert(position, method);
    notifyListeners();

    unawaited(
      add(method).catchError(
        (Object error) => debugPrint('Firestore restore error: $error'),
      ),
    );
  }

  Future<void> _deleteDocument(String id, bool wasDefault) async {
    await _collection.doc(id).delete();

    // If we deleted the default, give the "default" tag to someone else.
    if (wasDefault) {
      final remaining = _methods.where((m) => m.id != id).toList();
      if (remaining.isNotEmpty) {
        await _collection.doc(remaining.first.id).update({'isDefault': true});
      }
    }
  }

  PaymentMethod? _byRawId(String id) {
    for (final m in _list) {
      if (m.id == id) return m;
    }
    return null;
  }

  // ----------------------------------------------------------------
  // GUEST (memory only)
  // ----------------------------------------------------------------

  /// Adds or replaces one method in the guest list, keeping exactly one default.
  void _guestWrite(PaymentMethod method, bool isDefault) {
    final saved = method.copyWith(isDefault: isDefault);
    final exists = _guestMethods.any((m) => m.id == method.id);

    final next = [
      for (final m in _guestMethods)
        if (m.id == method.id)
          saved
        else
          (isDefault && m.isDefault ? m.copyWith(isDefault: false) : m),
      if (!exists) saved,
    ];

    // Nobody is the default: pick the first OTHER method (or this one).
    if (next.isNotEmpty && !next.any((m) => m.isDefault)) {
      final pick = next.indexWhere((m) => m.id != method.id);
      final index = pick == -1 ? 0 : pick;
      next[index] = next[index].copyWith(isDefault: true);
    }

    _guestMethods
      ..clear()
      ..addAll(next);
    notifyListeners();
  }

  void _ensureGuestDefault() {
    if (_guestMethods.isNotEmpty && !_guestMethods.any((m) => m.isDefault)) {
      _guestMethods[0] = _guestMethods[0].copyWith(isDefault: true);
    }
  }

  // ----------------------------------------------------------------
  // GUEST -> ACCOUNT
  // ----------------------------------------------------------------

  /// Copies the methods the guest made into the account that just logged in,
  /// then resets the guest list. Methods the account already has (the presets)
  /// are never overwritten. Safe to call many times.
  ///
  /// Returns old id -> new id for guest methods whose number was already taken
  /// in the account (e.g. both have a '0005'). The guest's transactions must be
  /// pointed at the new id; guest_migration.dart does that.
  Future<Map<String, String>> migrateGuestData() async {
    if (!_loggedIn) return {};
    final uid = _userId;

    await _setup; // wait until the presets were added to the account

    final cloud = await _collectionFor(uid).get();
    final existingIds = cloud.docs.map((d) => d.id).toSet();
    final presetIds = _presets.map((p) => p.id).toSet();
    final taken = {...existingIds, ..._guestMethods.map((m) => m.id)};
    final remap = <String, String>{};

    final batch = _db.batch();
    var changed = false;
    for (final m in _guestMethods) {
      var newId = m.id;
      if (existingIds.contains(m.id)) {
        if (presetIds.contains(m.id)) continue; // same preset: already there
        // A method the guest made, with a number the account already uses.
        newId = _nextId(taken);
        taken.add(newId);
        remap[m.id] = newId;
      }
      batch.set(_collectionFor(uid).doc(newId), {
        ...m.toMap(),
        'payMethodID': newId,
        'userID': uid,
        // Never take the "default" tag away from a method the account has.
        'isDefault': existingIds.isEmpty && m.isDefault,
      });
      changed = true;
    }
    if (changed) await batch.commit();

    _guestMethods
      ..clear()
      ..addAll(_presets);
    notifyListeners();
    return remap;
  }
}

class _MonthStat {
  int count = 0;
  double total = 0;
}
