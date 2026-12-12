import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';

import '../models/app_notification.dart';
import '../models/recurring_transaction.dart';
import '../models/transaction_item.dart';
import 'transaction_repository.dart';


class RecurringStore extends ChangeNotifier {
  RecurringStore._() {
    FirebaseAuth.instance.authStateChanges().listen(_onUserChanged);
    // Come back to the app on a new day -> post what became due.
    WidgetsBinding.instance.addObserver(_ResumeWatcher(processDue));
  }
  static final RecurringStore instance = RecurringStore._();

  /// Call once from main() so posting works from the very first screen
  /// (the store is otherwise only created when the Recurring page opens).
  void start() {}

  static const String _collectionName = 'recurring';

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final List<RecurringTransaction> _guestItems = []; // logged out
  List<RecurringTransaction> _cloudItems = []; // logged in
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;

  bool _processing = false;
  bool _runAgain = false;

  bool get _loggedIn => FirebaseAuth.instance.currentUser != null;

  String get _userId {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('Please log in first.');
    return user.uid;
  }

  CollectionReference<Map<String, dynamic>> _collectionFor(String uid) =>
      _db.collection('users').doc(uid).collection(_collectionName);

  CollectionReference<Map<String, dynamic>> get _collection =>
      _collectionFor(_userId);

  // ----------------------------------------------------------------
  // READ
  // ----------------------------------------------------------------

  List<RecurringTransaction> get items =>
      List.unmodifiable(_loggedIn ? _cloudItems : _guestItems);

  String newId() => DateTime.now().microsecondsSinceEpoch.toString();

  void _onUserChanged(User? user) {
    _subscription?.cancel();
    _subscription = null;
    _cloudItems = []; // forget the previous user's data right away
    notifyListeners();

    if (user == null) return; // logged out: the guest list is used again

    _subscription = _collectionFor(user.uid).snapshots().listen(
      (snapshot) {
        _cloudItems = snapshot.docs
            .map((doc) => _fromMap(doc.id, doc.data()))
            .toList();
        notifyListeners();
        unawaited(processDue()); // something may be due
      },
      onError: (Object error) =>
          debugPrint('Firestore recurring read error: $error'),
    );
  }

  // ----------------------------------------------------------------
  // CREATE / UPDATE / DELETE
  // ----------------------------------------------------------------

  Future<void> add(RecurringTransaction t) async {
    if (!_loggedIn) {
      _guestItems.add(t);
      notifyListeners();
      await processDue();
      return;
    }
    await _collection.doc(t.id).set(_toMap(t, _userId)); // snapshot -> post
  }

  Future<void> update(RecurringTransaction t) async {
    if (!_loggedIn) {
      final i = _guestItems.indexWhere((e) => e.id == t.id);
      if (i == -1) return;
      _guestItems[i] = t;
      notifyListeners();
      await processDue();
      return;
    }
    await _collection.doc(t.id).set(_toMap(t, _userId));
  }

  /// Deleting a recurring item does NOT delete the transactions it already
  /// posted: those are real history.
  Future<void> delete(String id) async {
    if (!_loggedIn) {
      _guestItems.removeWhere((e) => e.id == id);
      notifyListeners();
      return;
    }
    await _collection.doc(id).delete();
  }

  // ----------------------------------------------------------------
  // POSTING
  // ----------------------------------------------------------------

  /// Turns everything that is due into real transactions, then sends the
  /// "due tomorrow" reminders. Safe to call any time, as often as you like.
  Future<void> processDue() async {
    if (_processing) {
      _runAgain = true; // something changed while we were busy: go again
      return;
    }
    _processing = true;
    try {
      do {
        _runAgain = false;
        await _processOnce();
      } while (_runAgain);
    } catch (error) {
      debugPrint('Recurring posting error: $error');
    } finally {
      _processing = false;
    }
  }

  Future<void> _processOnce() async {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final current = List<RecurringTransaction>.of(items);

    final posted = <TransactionItem>[];
    final updated = <RecurringTransaction>[];

    for (final r in current) {
      if (!r.active) continue;
      final dates = r.dueDatesUpTo(today);
      if (dates.isEmpty) continue;

      for (final d in dates) {
        posted.add(
          TransactionItem(
            id: 'rec_${r.id}_${_ymd(d)}',
            title: r.name,
            category: r.category,
            amount: r.amount,
            type: r.type == RecurringType.income
                ? TxType.income
                : TxType.expense,
            date: d,
            paymentMethod: r.paymentMethod,
            paymentMethodId: r.paymentMethodId,
          ),
        );
      }
      updated.add(r.copyWith(lastGenerated: dates.last));
    }

    if (posted.isNotEmpty) {
      // If the phone is offline Firestore keeps the writes and sends them
      // later, so we do not wait forever for the answer.
      await TransactionRepository.instance
          .addAll(posted)
          .timeout(const Duration(seconds: 15), onTimeout: () {});
      for (final r in updated) {
        await _saveLastGenerated(r).timeout(
          const Duration(seconds: 15),
          onTimeout: () {},
        );
      }
      _announcePosted(current, updated, posted.length);
    }

    _sendReminders();
  }

  Future<void> _saveLastGenerated(RecurringTransaction r) async {
    if (!_loggedIn) {
      final i = _guestItems.indexWhere((e) => e.id == r.id);
      if (i != -1) _guestItems[i] = r;
      notifyListeners();
      return;
    }
    await _collection.doc(r.id).update({
      'lastGenerated': Timestamp.fromDate(r.lastGenerated!),
    });
  }

  void _announcePosted(
    List<RecurringTransaction> before,
    List<RecurringTransaction> updated,
    int count,
  ) {
    String body;
    if (updated.length == 1 && count == 1) {
      final r = updated.first;
      body = '${r.name} (${currencySymbol()} ${formatMoney(r.amount)}) '
          'was added to your transactions.';
    } else {
      body = '$count recurring transactions were added to your transactions.';
    }
    NotificationStore.instance.addIfNew(
      AppNotification(
        id: 'rec-posted-${DateTime.now().microsecondsSinceEpoch}',
        title: 'Recurring transactions added',
        body: body,
        emoji: '🔁',
        severity: NotifSeverity.success,
        createdAt: DateTime.now(),
      ),
    );
  }

  /// One reminder the day before something is due (only for items with the
  /// "Remind me" switch on). The id includes the due date, so the same
  /// reminder is never shown twice.
  void _sendReminders() {
    for (final r in items) {
      if (!r.active || !r.remind || r.daysUntilDue != 1) continue;
      final due = r.nextDue;
      final verb =
          r.type == RecurringType.income ? 'will be added' : 'will be charged';
      NotificationStore.instance.addIfNew(
        AppNotification(
          id: 'rec-remind-${r.id}-${_ymd(due)}',
          title: 'Coming up: ${r.name}',
          body: '${currencySymbol()} ${formatMoney(r.amount)} $verb tomorrow.',
          emoji: '🔔',
          severity: NotifSeverity.warning,
          createdAt: DateTime.now(),
        ),
      );
    }
  }

  // ----------------------------------------------------------------
  // GUEST -> ACCOUNT
  // ----------------------------------------------------------------

  /// Copies the guest's recurring items into the account that just logged in,
  /// then clears the guest list. Safe to call many times.
  /// Points guest recurring items at a payment method's new id.
  void remapGuestPaymentIds(Map<String, String> remap) {
    if (remap.isEmpty) return;
    for (var i = 0; i < _guestItems.length; i++) {
      final to = remap[_guestItems[i].paymentMethodId];
      if (to != null) _guestItems[i] = _guestItems[i].copyWith(paymentMethodId: to);
    }
  }

  Future<void> migrateGuestData() async {
    if (!_loggedIn || _guestItems.isEmpty) return;
    final uid = _userId;
    final guestItems = List<RecurringTransaction>.of(_guestItems);

    final batch = _db.batch();
    for (final r in guestItems) {
      batch.set(_collectionFor(uid).doc(r.id), _toMap(r, uid));
    }
    await batch.commit();

    _guestItems.clear();
    notifyListeners();
  }

  // ----------------------------------------------------------------
  // RecurringTransaction  <->  Firestore Map
  // ----------------------------------------------------------------

  static String _ymd(DateTime d) =>
      '${d.year}${d.month.toString().padLeft(2, '0')}'
      '${d.day.toString().padLeft(2, '0')}';

  Map<String, dynamic> _toMap(RecurringTransaction t, String uid) {
    return {
      'recurringID': t.id, // PK
      'userID': uid, // FK (Users.userID)
      'name': t.name,
      'amount': t.amount,
      'type': t.type.name,
      'frequency': t.frequency.name,
      'category': t.category,
      'startDate': Timestamp.fromDate(t.startDate),
      'paymentMethod': t.paymentMethod,
      'paymentMethodId': t.paymentMethodId,
      'notes': t.notes,
      'active': t.active,
      'remind': t.remind,
      'lastGenerated':
          t.lastGenerated == null ? null : Timestamp.fromDate(t.lastGenerated!),
    };
  }

  RecurringTransaction _fromMap(String id, Map<String, dynamic> map) {
    DateTime? date(Object? v) => v is Timestamp ? v.toDate() : null;

    return RecurringTransaction(
      id: id,
      name: map['name'] as String? ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      type: map['type'] == 'income'
          ? RecurringType.income
          : RecurringType.expense,
      frequency: Frequency.values.firstWhere(
        (f) => f.name == map['frequency'],
        orElse: () => Frequency.monthly,
      ),
      category: map['category'] as String? ?? 'Other',
      startDate: date(map['startDate']) ?? DateTime.now(),
      paymentMethod: map['paymentMethod'] as String? ?? '',
      paymentMethodId: map['paymentMethodId'] as String?,
      notes: map['notes'] as String? ?? '',
      active: map['active'] as bool? ?? true,
      remind: map['remind'] as bool? ?? true,
      lastGenerated: date(map['lastGenerated']),
    );
  }
}

/// Calls [onResume] each time the app comes back to the foreground.
class _ResumeWatcher with WidgetsBindingObserver {
  final VoidCallback onResume;
  _ResumeWatcher(this.onResume);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) onResume();
  }
}
