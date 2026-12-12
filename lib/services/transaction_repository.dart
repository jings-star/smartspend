import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/transaction_item.dart';


class TransactionRepository extends ChangeNotifier {
  TransactionRepository._() {
    // Whenever someone logs in or out, switch to the right data.
    FirebaseAuth.instance.authStateChanges().listen(_onUserChanged);
  }
  static final TransactionRepository instance = TransactionRepository._();

  /// The "table" name. Typed only here.
  static const String _collectionName = 'transactions';

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final List<TransactionItem> _guestItems = []; // used when logged out
  List<TransactionItem> _cloudItems = []; // used when logged in
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  bool get _loggedIn => FirebaseAuth.instance.currentUser != null;

  String get _userId {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please log in first.');
    return user.uid;
  }

  CollectionReference<Map<String, dynamic>> _collectionFor(String uid) {
    return _db.collection('users').doc(uid).collection(_collectionName);
  }

  CollectionReference<Map<String, dynamic>> get _collection =>
      _collectionFor(_userId);

  // ----------------------------------------------------------------
  // READ
  // ----------------------------------------------------------------

  List<TransactionItem> get items =>
      List.unmodifiable(_loggedIn ? _cloudItems : _guestItems);

  void _onUserChanged(User? user) {
    _subscription?.cancel();
    _subscription = null;

    _cloudItems = [];
    notifyListeners();

    if (user == null) return;

    _subscription = _collectionFor(user.uid).snapshots().listen(
      (snapshot) {
        _cloudItems = snapshot.docs
            .map((doc) => _fromDocument(doc.id, doc.data()))
            .toList();
        notifyListeners();
      },
      onError: (Object error) =>
          debugPrint('Firestore transactions read error: $error'),
    );
  }

  // ----------------------------------------------------------------
  // CREATE
  // ----------------------------------------------------------------

  /// The next [count] ids in the format tx0001, tx0002, tx0003 ...
  /// Continues after the highest number already used. Old time-based ids and
  /// recurring ids (rec_...) are ignored. Call right before saving.
  List<String> nextIds(int count) {
    final start = _maxNumber(items.map((t) => t.id));
    return [for (var i = 1; i <= count; i++) _formatId(start + i)];
  }

  static final _idPattern = RegExp(r'^tx(\d+)$');

  static int _maxNumber(Iterable<String> ids) {
    var max = 0;
    for (final id in ids) {
      final m = _idPattern.firstMatch(id);
      if (m == null) continue;
      final n = int.parse(m.group(1)!);
      if (n > max) max = n;
    }
    return max;
  }

  static String _formatId(int n) => 'tx${n.toString().padLeft(4, '0')}';

  static TransactionItem _withId(TransactionItem t, String id) =>
      t.copyWith(id: id);

  /// True when a saved document is the very same transaction as [t]
  /// (so a retried migration does not add it twice).
  static bool _sameRecord(Map<String, dynamic> doc, TransactionItem t) {
    final date = doc['date'];
    return (doc['amount'] as num?)?.toDouble() == t.amount &&
        ((doc['notes'] ?? doc['title']) as String? ?? '') == t.title &&
        date is Timestamp &&
        date.toDate().isAtSameMomentAs(t.date);
  }

  Future<void> addAll(List<TransactionItem> newItems) async {
    if (newItems.isEmpty) return;

    if (!_loggedIn) {
      // Same id = same transaction (e.g. a recurring bill): never add it twice.
      final known = _guestItems.map((t) => t.id).toSet();
      _guestItems.addAll(newItems.where((t) => known.add(t.id)));
      notifyListeners();
      return;
    }

    final batch = _db.batch();
    for (final item in newItems) {
      batch.set(_collection.doc(item.id), _toDocument(item));
    }
    await batch.commit();
  }

  // ----------------------------------------------------------------
  // UPDATE  (one transaction can become several, when it is split)
  // ----------------------------------------------------------------

  Future<void> replace(String oldId, List<TransactionItem> newItems) async {
    if (!_loggedIn) {
      final index = _guestItems.indexWhere((t) => t.id == oldId);
      if (index == -1) return;
      _guestItems
        ..removeAt(index)
        ..insertAll(index, newItems);
      notifyListeners();
      return;
    }

    final batch = _db.batch();
    // If the id stays the same, set() below simply overwrites it.
    if (!newItems.any((t) => t.id == oldId)) {
      batch.delete(_collection.doc(oldId));
    }
    for (final item in newItems) {
      batch.set(_collection.doc(item.id), _toDocument(item));
    }
    await batch.commit();
  }

  // ----------------------------------------------------------------
  // DELETE
  // ----------------------------------------------------------------

  /// Like [replace], but for a split transaction: [oldIds] are ALL its lines
  /// (they are removed), [newItems] are what takes their place.
  Future<void> replaceMany(
      List<String> oldIds, List<TransactionItem> newItems) async {
    if (!_loggedIn) {
      final first = _guestItems.indexWhere((t) => oldIds.contains(t.id));
      if (first == -1) return;
      _guestItems.removeWhere((t) => oldIds.contains(t.id));
      _guestItems.insertAll(first.clamp(0, _guestItems.length), newItems);
      notifyListeners();
      return;
    }

    final keep = newItems.map((t) => t.id).toSet();
    final batch = _db.batch();
    for (final id in oldIds) {
      if (!keep.contains(id)) batch.delete(_collection.doc(id));
    }
    for (final item in newItems) {
      batch.set(_collection.doc(item.id), _toDocument(item));
    }
    await batch.commit();
  }

  /// Deletes every line of a split transaction in one go.
  Future<void> deleteMany(List<String> ids) async {
    if (!_loggedIn) {
      _guestItems.removeWhere((t) => ids.contains(t.id));
      notifyListeners();
      return;
    }
    final batch = _db.batch();
    for (final id in ids) {
      batch.delete(_collection.doc(id));
    }
    await batch.commit();
  }

  Future<void> delete(String id) async {
    if (!_loggedIn) {
      _guestItems.removeWhere((t) => t.id == id);
      notifyListeners();
      return;
    }
    await _collection.doc(id).delete();
  }

  // ----------------------------------------------------------------
  // GUEST -> ACCOUNT
  // ----------------------------------------------------------------

  /// Copies the guest's transactions into the account that just logged in,
  /// then clears the guest memory. Safe to call many times: with nothing to
  /// copy it does nothing, and saving the same id twice never duplicates.
  /// Points guest transactions at a payment method's new id (see
  /// PaymentRepository.migrateGuestData). Call before migrateGuestData().
  void remapGuestPaymentIds(Map<String, String> remap) {
    if (remap.isEmpty) return;
    for (var i = 0; i < _guestItems.length; i++) {
      final t = _guestItems[i];
      final to = remap[t.paymentMethodId];
      if (to == null) continue;
      _guestItems[i] = t.copyWith(paymentMethodId: to);
    }
  }

  Future<void> migrateGuestData() async {
    if (!_loggedIn || _guestItems.isEmpty) return;

    final rawGuestItems = List<TransactionItem>.of(_guestItems);

    // Guest ids (tx0001...) can clash with ids the account already has.
    // Saving over them would erase the account's transaction, so a guest item
    // that clashes with a DIFFERENT saved transaction gets the next free id.
    final cloudDocs = {
      for (final d in (await _collection.get()).docs) d.id: d.data(),
    };
    var n = _maxNumber([...cloudDocs.keys, ...rawGuestItems.map((t) => t.id)]);
    // A guest split group whose id the account already uses would merge with
    // that group, so it gets a new group id (unless it was already saved).
    final cloudGroups = {
      for (final d in cloudDocs.values)
        if (d['splitGroupId'] is String) d['splitGroupId'] as String,
    };
    final groupMap = <String, String>{};
    for (final g in rawGuestItems.map((t) => t.splitGroupId).whereType<String>().toSet()) {
      final alreadySaved = rawGuestItems.any((t) =>
          t.splitGroupId == g &&
          cloudDocs[t.id] != null &&
          _sameRecord(cloudDocs[t.id]!, t));
      if (!alreadySaved && cloudGroups.contains(g)) groupMap[g] = _formatId(++n);
    }

    final guestItems = <TransactionItem>[];
    for (final original in rawGuestItems) {
      final item = groupMap.containsKey(original.splitGroupId)
          ? original.copyWith(splitGroupId: groupMap[original.splitGroupId])
          : original;
      final saved = cloudDocs[item.id];
      if (saved == null || _sameRecord(saved, item)) {
        guestItems.add(item);
      } else {
        guestItems.add(_withId(item, _formatId(++n)));
      }
    }

    // Firestore allows up to 500 writes per batch, so we save in chunks.
    for (var start = 0; start < guestItems.length; start += 400) {
      final batch = _db.batch();
      for (final item in guestItems.skip(start).take(400)) {
        batch.set(_collection.doc(item.id), _toDocument(item));
      }
      await batch.commit();
    }

    _guestItems.clear();
    notifyListeners();
  }

  // ----------------------------------------------------------------
  // TransactionItem  <->  Firestore Map
  // ----------------------------------------------------------------

  Map<String, dynamic> _toDocument(TransactionItem item) {
    return {
      'transactionID': item.id, // PK
      'userID': _userId, // FK (Users.userID)
      'notes': item.title,
      'category': item.category,
      'amount': item.amount,
      'type': item.type.name, // 'income' or 'expense'
      'date': Timestamp.fromDate(item.date),
      'paymentMethod': item.paymentMethod,
      'paymentMethodId': item.paymentMethodId,
      'receiptPath': item.receiptPath,
      'splitGroupId': item.splitGroupId,
      'splitTitle': item.splitTitle,
    };
  }

  TransactionItem _fromDocument(String id, Map<String, dynamic> map) {
    final rawDate = map['date'];
    return TransactionItem(
      id: id,
      title: (map['notes'] ?? map['title']) as String? ?? '',
      category: map['category'] as String? ?? 'Other',
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      type: map['type'] == 'income' ? TxType.income : TxType.expense,
      date: rawDate is Timestamp ? rawDate.toDate() : DateTime.now(),
      paymentMethod: map['paymentMethod'] as String? ?? '',
      paymentMethodId: map['paymentMethodId'] as String?,
      receiptPath: map['receiptPath'] as String?,
      splitGroupId: map['splitGroupId'] as String?,
      splitTitle: map['splitTitle'] as String?,
    );
  }
}
