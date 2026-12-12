import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../models/app_notification.dart';
import '../models/budget.dart';
import '../models/recurring_transaction.dart' show currencySymbol, formatMoney;
import '../models/transaction_item.dart';
import 'budget_style_service.dart';
import 'category_store.dart';
import 'onboarding_repository.dart';
import 'preferences_store.dart';
import 'transaction_repository.dart';


class BudgetStore extends ChangeNotifier {
  BudgetStore._();
  static final BudgetStore instance = BudgetStore._();

  static const String _collectionName = 'budgets';

  final FirebaseFirestore _db = FirebaseFirestore.instance;

  final List<Budget> _guestItems = [];
  List<Budget> _cloudItems = [];
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _subscription;
  bool _started = false;

  bool get _loggedIn => FirebaseAuth.instance.currentUser != null;

  CollectionReference<Map<String, dynamic>> _collectionFor(String uid) =>
      _db.collection('users').doc(uid).collection(_collectionName);

  void start() {
    if (_started) return;
    _started = true;

    FirebaseAuth.instance.authStateChanges().listen(_onUserChanged);

    TransactionRepository.instance.addListener(() {
      notifyListeners();
      _checkAlerts();
    });


    void styleChanged() {
      notifyListeners();
      _checkAlerts();
    }

    PreferencesStore.budgetStyle.addListener(styleChanged);
    PreferencesStore.savedMonths.addListener(styleChanged);
    PreferencesStore.savingsPercent.addListener(styleChanged);
    OnboardingRepository.instance.addListener(styleChanged);
  }

  void _onUserChanged(User? user) {
    _subscription?.cancel();
    _subscription = null;

    _cloudItems = [];
    notifyListeners();

    if (user == null) return;

    _subscription = _collectionFor(user.uid).snapshots().listen(
      (snapshot) {
        final loaded = <Budget>[];
        for (final doc in snapshot.docs) {
          final b = _fromDocument(doc.id, doc.data());
          if (b != null) loaded.add(b);
        }
        loaded.sort((a, b) => a.id.compareTo(b.id));
        _cloudItems = loaded;
        notifyListeners();
        _checkAlerts();
      },
      onError: (Object error) =>
          debugPrint('Firestore budgets read error: $error'),
    );
  }

  // ----------------------------------------------------------------
  // READ
  // ----------------------------------------------------------------

  List<Budget> get _raw => _loggedIn ? _cloudItems : _guestItems;


  List<Budget> get items => List.unmodifiable([
        for (final b in _raw) b.copyWith(spent: spentFor(b)),
      ]);

  String newId() => DateTime.now().microsecondsSinceEpoch.toString();


  List<String> availableCategories({String? keep}) {
    final names = CategoryStore.instance.names(true);
    return [
      if (keep != null && !names.contains(keep)) keep,
      for (final c in names)
        if (c == keep || !_raw.any((b) => b.category == c)) c,
    ];
  }

  // ----------------------------------------------------------------
  // SPENT (from the transactions)
  // ----------------------------------------------------------------

  static (DateTime, DateTime) periodRange(BudgetPeriod period, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    switch (period) {
      case BudgetPeriod.weekly:
        final start = today.subtract(Duration(days: today.weekday - 1));
        return (start, start.add(const Duration(days: 7)));
      case BudgetPeriod.monthly:
        return (DateTime(now.year, now.month), DateTime(now.year, now.month + 1));
      case BudgetPeriod.yearly:
        return (DateTime(now.year), DateTime(now.year + 1));
    }
  }

  double _spentBetween(String category, DateTime from, DateTime to) {
    final key = category.trim().toLowerCase();
    var total = 0.0;
    for (final t in TransactionRepository.instance.items) {
      if (t.type != TxType.expense) continue;
      if (t.category.trim().toLowerCase() != key) continue;
      if (t.date.isBefore(from) || !t.date.isBefore(to)) continue;
      total += t.amount;
    }
    return total;
  }

  double spentFor(Budget b) {
    final (from, to) = periodRange(b.period, DateTime.now());
    return _spentBetween(b.category, from, to);
  }


  List<double> spentByWeek(Budget b) {
    final now = DateTime.now();
    final lastDay = DateTime(now.year, now.month + 1, 0).day;
    final bounds = [1, 8, 15, 22, lastDay + 1];
    return [
      for (var i = 0; i < 4; i++)
        _spentBetween(
          b.category,
          DateTime(now.year, now.month, bounds[i]),
          DateTime(now.year, now.month, bounds[i + 1]),
        ),
    ];
  }

  // ----------------------------------------------------------------
  // THIS WEEK (uses the saved weekly split)
  // ----------------------------------------------------------------


  static int weekIndexOf(DateTime date) => ((date.day - 1) ~/ 7).clamp(0, 3);


  double? weekAllocation(Budget b) {
    final split = b.weeklySplit;
    if (split == null || split.length != 4) return null;
    return split[weekIndexOf(DateTime.now())];
  }

  double weekSpent(Budget b) => spentByWeek(b)[weekIndexOf(DateTime.now())];

  BudgetStatus? weekStatus(Budget b) {
    final alloc = weekAllocation(b);
    if (alloc == null || alloc <= 0) return null;
    final progress = weekSpent(b) / alloc;
    if (progress > 1) return BudgetStatus.over;
    if (b.alertEnabled && progress >= b.alertThreshold / 100) {
      return BudgetStatus.warning;
    }
    return BudgetStatus.safe;
  }

  // ----------------------------------------------------------------
  // ALERTS
  // ----------------------------------------------------------------


  void _checkAlerts() {
    final now = DateTime.now();
    final symbol = currencySymbol();
    final style = BudgetStyleService.current;

    for (final b in items) {
      if (!b.alertEnabled || b.amount <= 0) continue;

      final (from, _) = periodRange(b.period, now);
      final period = '${from.year}-${from.month}-${from.day}';

      if (style == BudgetStyle.envelope && b.progress >= 1) {
        final over = b.spent - b.amount;
        NotificationStore.instance.addIfNew(AppNotification(
          id: 'budget-envelope-empty-${b.id}-$period',
          title: '${b.category} envelope is empty',
          body: over > 0.005
              ? 'You are $symbol ${formatMoney(over)} over this envelope. '
                  'Move money from another envelope or stop spending on '
                  '${b.category}.'
              : 'You used all of your $symbol ${formatMoney(b.amount)} '
                  '${b.category} envelope. Stop spending on it, or move '
                  'money from another envelope.',
          emoji: '✉️',
          severity: NotifSeverity.critical,
          createdAt: now,
        ));
        _checkWeekAlert(b, now, symbol);
        continue;
      }

      if (b.status == BudgetStatus.over) {
        final over = b.spent - b.amount;
        NotificationStore.instance.addIfNew(AppNotification(
          id: 'budget-over-${b.id}-$period',
          title: '${b.category} budget exceeded',
          body: 'You are $symbol ${formatMoney(over)} over your '
              '$symbol ${formatMoney(b.amount)} ${b.period.label.toLowerCase()} '
              'budget.',
          emoji: '🚨',
          severity: NotifSeverity.critical,
          createdAt: now,
        ));
      } else if (b.status == BudgetStatus.warning) {
        final left = b.amount - b.spent;
        NotificationStore.instance.addIfNew(AppNotification(
          id: 'budget-warn-${b.id}-$period',
          title: '${b.category} budget alert',
          body: '${b.category} reached ${b.percent}% of its '
              '$symbol ${formatMoney(b.amount)} budget. '
              '$symbol ${formatMoney(left)} left.',
          emoji: '⚠️',
          severity: NotifSeverity.warning,
          createdAt: now,
        ));
      }

      _checkWeekAlert(b, now, symbol);
    }

    _checkStyleAlerts(now, symbol);
  }


  void _checkWeekAlert(Budget b, DateTime now, String symbol) {
    final status = weekStatus(b);
    final alloc = weekAllocation(b);
    if (status == null || alloc == null || status == BudgetStatus.safe) return;
    if (b.status == BudgetStatus.over) return;

    final w = weekIndexOf(now);
    final spent = weekSpent(b);
    final key = '${b.id}-${now.year}-${now.month}-w$w';

    if (status == BudgetStatus.over) {
      NotificationStore.instance.addIfNew(AppNotification(
        id: 'budget-week-over-$key',
        title: '${b.category}: week ${w + 1} limit exceeded',
        body: 'You are $symbol ${formatMoney(spent - alloc)} over this '
            "week's $symbol ${formatMoney(alloc)} allocation.",
        emoji: '🚨',
        severity: NotifSeverity.critical,
        createdAt: now,
      ));
    } else {
      NotificationStore.instance.addIfNew(AppNotification(
        id: 'budget-week-warn-$key',
        title: '${b.category}: week ${w + 1} alert',
        body: 'You have used $symbol ${formatMoney(spent)} of this '
            "week's $symbol ${formatMoney(alloc)}. "
            '$symbol ${formatMoney(alloc - spent)} left.',
        emoji: '⚠️',
        severity: NotifSeverity.warning,
        createdAt: now,
      ));
    }
  }

  void _checkStyleAlerts(DateTime now, String symbol) {
    final ym = BudgetStyleService.monthKey(now);
    final warnAt =
        (commonAlertThreshold ?? defaultBudgetAlertThreshold) / 100;
    String m(double v) => '$symbol ${formatMoney(v)}';

    switch (BudgetStyleService.current) {
      case BudgetStyle.rule503020:
        {
          final r = BudgetStyleService.rule503020();
          if (r == null) return;
          final groups = [
            ('needs', 'Needs', 50, r.needsSpent, r.needsCap),
            ('wants', 'Wants', 30, r.wantsSpent, r.wantsCap),
          ];
          for (final (key, label, pct, spent, cap) in groups) {
            if (cap <= 0) continue;
            if (spent > cap) {
              NotificationStore.instance.addIfNew(AppNotification(
                id: 'style-503020-$key-over-$ym',
                title: '$label are over their $pct% share',
                body: 'You spent ${m(spent)} on $label, ${m(spent - cap)} '
                    'more than the ${m(cap)} limit.',
                emoji: '🚨',
                severity: NotifSeverity.critical,
                createdAt: now,
              ));
            } else if (spent / cap >= warnAt) {
              NotificationStore.instance.addIfNew(AppNotification(
                id: 'style-503020-$key-warn-$ym',
                title: '$label are close to their $pct% share',
                body: '${m(spent)} of ${m(cap)} used. ${m(cap - spent)} left.',
                emoji: '⚠️',
                severity: NotifSeverity.warning,
                createdAt: now,
              ));
            }
          }
        }
      case BudgetStyle.zeroBased:
        {
          final income = BudgetStyleService.monthlyIncome();
          if (income == null) return;
          final assigned = BudgetStyleService.assignedMonthly();
          if (assigned > income + 0.005) {
            NotificationStore.instance.addIfNew(AppNotification(
              id: 'style-zero-over-$ym',
              title: 'Budgets are more than your income',
              body: 'You assigned ${m(assigned)} but your income is '
                  '${m(income)}. Lower a budget by ${m(assigned - income)}.',
              emoji: '🎯',
              severity: NotifSeverity.warning,
              createdAt: now,
            ));
          }
        }
      case BudgetStyle.payYourselfFirst:
        {
          final target = BudgetStyleService.savingsTarget();
          if (target == null || target <= 0) return;
          if (BudgetStyleService.incomeLoggedThisMonth() > 0 &&
              !BudgetStyleService.savedThisMonth) {
            NotificationStore.instance.addIfNew(AppNotification(
              id: 'style-payfirst-$ym',
              title: 'Pay yourself first',
              body: 'Your income arrived. Set aside ${m(target)} '
                  '(${BudgetStyleService.savingsPercent}%) before you spend.',
              emoji: '🐷',
              severity: NotifSeverity.warning,
              createdAt: now,
            ));
          }
        }
      case BudgetStyle.envelope:
        break;
    }
  }

  // ----------------------------------------------------------------
  // CREATE / UPDATE / DELETE
  // ----------------------------------------------------------------

  void add(Budget b) {
    if (!_loggedIn) {
      _guestItems.add(b);
      notifyListeners();
      _checkAlerts();
      return;
    }
    _write(b);
  }

  void update(Budget b) {
    if (!_loggedIn) {
      final i = _guestItems.indexWhere((e) => e.id == b.id);
      if (i == -1) return;
      _guestItems[i] = b;
      notifyListeners();
      _checkAlerts();
      return;
    }
    _write(b);
  }

  void delete(String id) {
    if (!_loggedIn) {
      _guestItems.removeWhere((e) => e.id == id);
      notifyListeners();
      return;
    }
    final user = FirebaseAuth.instance.currentUser!;
    _collectionFor(user.uid).doc(id).delete().catchError(
        (Object e) => debugPrint('Could not delete budget: $e'));
  }


  void _write(Budget b) {
    final user = FirebaseAuth.instance.currentUser!;
    _collectionFor(user.uid).doc(b.id).set(_toDocument(b)).catchError(
        (Object e) => debugPrint('Could not save budget: $e'));
  }

  int? get commonAlertThreshold {
    if (_raw.isEmpty) return null;
    final counts = <int, int>{};
    for (final b in _raw) {
      counts[b.alertThreshold] = (counts[b.alertThreshold] ?? 0) + 1;
    }
    return counts.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  /// Sets the same alert level (50 / 70 / 80 / 90) on every budget.
  void setAlertThresholdForAll(int percent) {
    for (final b in List.of(_raw)) {
      if (b.alertThreshold == percent) continue;
      update(b.copyWith(alertThreshold: percent));
    }
  }

  // ----------------------------------------------------------------
  // GUEST -> ACCOUNT
  // ----------------------------------------------------------------


  Future<void> migrateGuestData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || _guestItems.isEmpty) return;

    final existing = await _collectionFor(user.uid).get();
    final taken = {
      for (final d in existing.docs)
        ((d.data()['category'] as String?) ?? '').toLowerCase(),
    };

    final batch = _db.batch();
    for (final b in _guestItems) {
      if (taken.contains(b.category.toLowerCase())) continue;
      batch.set(_collectionFor(user.uid).doc(b.id), _toDocument(b));
    }
    await batch.commit();

    _guestItems.clear();
    notifyListeners();
  }

  // ----------------------------------------------------------------
  // Firestore <-> Budget   ("spent" is never saved: it is calculated)
  // ----------------------------------------------------------------

  static Map<String, dynamic> _toDocument(Budget b) => {
        'category': b.category,
        'amount': b.amount,
        'period': b.period.name,
        'alertEnabled': b.alertEnabled,
        'alertThreshold': b.alertThreshold,
        'weeklySplit': b.weeklySplit,
        'group': b.group?.name,
      };

  static Budget? _fromDocument(String id, Map<String, dynamic> data) {
    final category = data['category'] as String?;
    final amount = (data['amount'] as num?)?.toDouble();
    if (category == null || amount == null) return null;

    final split = data['weeklySplit'];
    return Budget(
      id: id,
      category: category,
      amount: amount,
      period: BudgetPeriod.values.firstWhere(
        (p) => p.name == data['period'],
        orElse: () => BudgetPeriod.monthly,
      ),
      alertEnabled: data['alertEnabled'] as bool? ?? true,
      alertThreshold:
          (data['alertThreshold'] as num?)?.toInt() ?? defaultBudgetAlertThreshold,
      weeklySplit: split is List
          ? [for (final v in split) (v as num).toDouble()]
          : null,
      group: data['group'] == 'need'
          ? BudgetGroup.need
          : data['group'] == 'want'
              ? BudgetGroup.want
              : null,
    );
  }
}