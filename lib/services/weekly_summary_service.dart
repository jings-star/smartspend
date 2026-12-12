import 'package:firebase_auth/firebase_auth.dart';

import '../models/app_notification.dart';
import '../widgets/dashboard_data.dart';
import 'transaction_repository.dart';


class WeeklySummaryService {
  WeeklySummaryService._();
  static final WeeklySummaryService instance = WeeklySummaryService._();

  bool _started = false;
  String? _handledWeek;

  /// Call once (the Dashboard does this when it opens).
  void start() {
    if (_started) return;
    _started = true;

    // A different account may log in on the same device.
    FirebaseAuth.instance.authStateChanges().listen((_) => _handledWeek = null);

    TransactionRepository.instance.addListener(_check);
    NotificationStore.instance.addListener(_check);
    _check();
  }

  static String _key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String _rangeLabel(DateTime a, DateTime b) => a.month == b.month
      ? '${a.day}-${b.day} ${monthShort(b)}'
      : '${a.day} ${monthShort(a)} - ${b.day} ${monthShort(b)}';

  void _check() {
    // Guests are not saved anywhere, so no summary for them.
    if (FirebaseAuth.instance.currentUser == null) return;

    final store = NotificationStore.instance;
    if (!store.settingsLoaded) return;

    final items = TransactionRepository.instance.items;
    if (items.isEmpty) return; // still loading, or nothing to summarise

    final now = DateTime.now();
    final thisMonday = DateTime(
      now.year,
      now.month,
      now.day - (now.weekday - 1),
    );
    final key = _key(thisMonday);
    if (store.lastSummaryWeek == key || _handledWeek == key) return;
    if (store.isSnoozed) return; // try again at the next app start

    _handledWeek = key;

    // The week that just ended (Mon-Sun) and the week before it.
    final lastMonday = DateTime(
      thisMonday.year,
      thisMonday.month,
      thisMonday.day - 7,
    );
    final lastSunday = DateTime(
      thisMonday.year,
      thisMonday.month,
      thisMonday.day - 1,
    );
    final beforeMonday = DateTime(
      thisMonday.year,
      thisMonday.month,
      thisMonday.day - 14,
    );
    final beforeSunday = DateTime(
      thisMonday.year,
      thisMonday.month,
      thisMonday.day - 8,
    );

    final week = PeriodStats.range(items, lastMonday, lastSunday);
    if (week.expense <= 0 && week.income <= 0) {
      store.setLastSummaryWeek(key); // nothing happened last week
      return;
    }

    final before = PeriodStats.range(items, beforeMonday, beforeSunday);
    final change = before.expense > 0
        ? (week.expense - before.expense) / before.expense * 100
        : null;
    // Warning and Critical are for budget alerts only, so a weekly summary
    // is always a Success message (the text still says if spending went up).
    const severity = NotifSeverity.success;

    if (!store.isTypeEnabled(severity)) {
      store.setLastSummaryWeek(key); // this type is turned off
      return;
    }

    final top = week.categories.isEmpty ? null : week.categories.first;
    final body = StringBuffer()
      ..write(
        'Last week (${_rangeLabel(lastMonday, lastSunday)}) you spent '
        '${fmtMoney(week.expense)}',
      );
    if (week.income > 0) body.write(' and earned ${fmtMoney(week.income)}');
    body.write('.');
    if (top != null) {
      body.write(' Top category: ${top.key} (${fmtMoney(top.value)}).');
    }
    if (change != null) {
      body.write(
        ' Spending is ${change >= 0 ? 'up' : 'down'} '
        '${change.abs().round()}% vs the week before.',
      );
    }

    final added = store.add(
      AppNotification(
        id: 'weekly_${key.replaceAll('-', '')}',
        title: 'Weekly summary',
        body: body.toString(),
        emoji: '📊',
        severity: severity,
        createdAt: DateTime.now(),
      ),
    );
    if (added) store.setLastSummaryWeek(key);
  }
}
