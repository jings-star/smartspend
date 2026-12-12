import 'package:flutter/material.dart';
import '../models/transaction_item.dart';

const _monthsLong = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _monthsShort = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String monthLong(DateTime d) => _monthsLong[d.month - 1];
String monthShort(DateTime d) => _monthsShort[d.month - 1];

/// "July 2026"
String monthYear(DateTime d) => '${_monthsLong[d.month - 1]} ${d.year}';

/// "Jul 2026"
String monthShortYear(DateTime d) => '${_monthsShort[d.month - 1]} ${d.year}';

/// "RM3,200" (decimals only when needed)
String fmtMoney(double v) {
  final whole = v == v.roundToDouble();
  final s = whole ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  final parts = s.split('.');
  final neg = parts[0].startsWith('-');
  final digits = neg ? parts[0].substring(1) : parts[0];
  final withCommas = digits.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return '${neg ? '-' : ''}RM$withCommas${parts.length > 1 ? '.${parts[1]}' : ''}';
}

// ---------------------------------------------------------------------------
// Category colours: every common category has its own colour. Categories the
// user created get one from the spare palette (same name = same colour).
// ---------------------------------------------------------------------------

const Map<String, int> _catColors = {
  'Food': 0xFFB0543F, // red
  'Bills': 0xFFBE8A3F, // gold
  'Groceries': 0xFF6B8F5E, // green
  'Transport': 0xFF4F6FAE, // blue
  'Shopping': 0xFF7B5EBA, // purple
  'Entertainment': 0xFFE08A3C, // orange
  'Health': 0xFF3E9A9A, // teal
  'Education': 0xFF8C6A4F, // brown
  'Personal Care': 0xFFD98DB3, // pink
  'Other': 0xFF9C8E7B, // grey
};

const List<int> _sparePalette = [
  0xFF5B8DB8,
  0xFFA3B14B,
  0xFFC46D8E,
  0xFF3E9A9A,
  0xFF8C6A4F,
  0xFFD98DB3,
];

int catColorInt(String category) {
  final fixed = _catColors[category];
  if (fixed != null) return fixed;
  var h = 0;
  for (final c in category.toLowerCase().codeUnits) {
    h = (h * 31 + c) & 0x7fffffff;
  }
  return _sparePalette[h % _sparePalette.length];
}

Color catColor(String category) => Color(catColorInt(category));

String catEmoji(String category) =>
    category == 'Other' ? '📦' : (kCategoryEmoji[category] ?? '📦');

// ---------------------------------------------------------------------------
// Date helpers
// ---------------------------------------------------------------------------

DateTime monthOf(DateTime d) => DateTime(d.year, d.month);

bool sameMonth(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month;

/// Week buckets: days 1-7 = week 0, 8-14 = 1, 15-21 = 2, 22+ = 3.
int weekOfMonth(DateTime d) => ((d.day - 1) ~/ 7).clamp(0, 3).toInt();

/// All distinct months that have transactions, oldest first.
List<DateTime> monthsIn(List<TransactionItem> all) {
  final set = <DateTime>{for (final t in all) monthOf(t.date)};
  final list = set.toList()..sort();
  return list;
}

// ---------------------------------------------------------------------------
// Stats
// ---------------------------------------------------------------------------

/// One part of the financial health score.
class HealthFactor {
  const HealthFactor(this.name, this.points, this.max, this.note);
  final String name;
  final int points;
  final int max;
  final String note;
}

/// The financial health score (0-100) split into its three parts.
class HealthBreakdown {
  const HealthBreakdown({required this.hasData, required this.factors});
  final bool hasData;
  final List<HealthFactor> factors;

  int get total => hasData
      ? factors.fold<int>(0, (sum, f) => sum + f.points).clamp(0, 100).toInt()
      : 0;
}

class PeriodStats {
  PeriodStats({
    required this.start,
    required this.end,
    required this.income,
    required this.expense,
    required this.categories,
    this.prevIncome,
    this.prevExpense,
    this.prevCategories = const <MapEntry<String, double>>[],
    this.prevPrevExpense,
  });

  final DateTime start;
  final DateTime end;
  final double income;
  final double expense;

  /// Expense categories, biggest first.
  final List<MapEntry<String, double>> categories;

  /// Previous month figures (null if there is no earlier data).
  final double? prevIncome;
  final double? prevExpense;
  final List<MapEntry<String, double>> prevCategories;

  /// Spending two months ago (used for last month's trend score).
  final double? prevPrevExpense;

  double get balance => income - expense;
  double get savedPct => income <= 0 ? 0 : balance / income;

  /// Kept for older code: score from income and expense only.
  static int scoreFor(double income, double expense) => breakdownFor(
    income: income,
    expense: expense,
    categories: const <MapEntry<String, double>>[],
    lastMonthExpense: null,
  ).total;

  /// Financial health score = 3 parts:
  ///   Savings rate     (max 50)  how much of the income was kept
  ///   Spending trend   (max 25)  spending vs last month
  ///   Category balance (max 25)  how spread out the spending is
  static HealthBreakdown breakdownFor({
    required double income,
    required double expense,
    required List<MapEntry<String, double>> categories,
    required double? lastMonthExpense,
  }) {
    if (income <= 0) {
      return const HealthBreakdown(
        hasData: false,
        factors: [
          HealthFactor(
            'Savings rate',
            0,
            50,
            'No income recorded for this month.',
          ),
          HealthFactor('Spending trend', 0, 25, 'Add income to calculate.'),
          HealthFactor('Category balance', 0, 25, 'Add income to calculate.'),
        ],
      );
    }

    // 1. Savings rate (30% or more of income kept = full 50 points)
    final saved = (income - expense) / income;
    final savingsPts = ((saved / 0.30).clamp(0.0, 1.0) * 50).round();
    final savingsNote = saved <= 0
        ? 'You spent all of your income.'
        : 'You kept ${(saved * 100).round()}% of your income '
              '(30% or more earns full points).';

    // 2. Spending trend vs last month
    int trendPts;
    String trendNote;
    if (lastMonthExpense == null || lastMonthExpense <= 0) {
      trendPts = 15;
      trendNote = 'No earlier month to compare with, so this part is neutral.';
    } else {
      final change = (expense - lastMonthExpense) / lastMonthExpense * 100;
      if (change <= -10) {
        trendPts = 25;
      } else if (change <= 0) {
        trendPts = 20;
      } else if (change <= 10) {
        trendPts = 12;
      } else if (change <= 25) {
        trendPts = 6;
      } else {
        trendPts = 0;
      }
      trendNote = change >= 0
          ? 'Spending is up ${change.round()}% vs last month.'
          : 'Spending is down ${change.abs().round()}% vs last month.';
    }

    // 3. Category balance (a very large top category lowers the score)
    int balancePts;
    String balanceNote;
    if (expense <= 0 || categories.isEmpty) {
      balancePts = 25;
      balanceNote = 'No spending recorded.';
    } else {
      final top = categories.first;
      final share = top.value / expense;
      if (share <= 0.35) {
        balancePts = 25;
      } else if (share <= 0.50) {
        balancePts = 18;
      } else if (share <= 0.65) {
        balancePts = 10;
      } else {
        balancePts = 5;
      }
      balanceNote = '${top.key} is ${(share * 100).round()}% of your spending.';
    }

    return HealthBreakdown(
      hasData: true,
      factors: [
        HealthFactor('Savings rate', savingsPts, 50, savingsNote),
        HealthFactor('Spending trend', trendPts, 25, trendNote),
        HealthFactor('Category balance', balancePts, 25, balanceNote),
      ],
    );
  }

  HealthBreakdown get healthBreakdown => breakdownFor(
    income: income,
    expense: expense,
    categories: categories,
    lastMonthExpense: prevExpense,
  );

  int get healthScore => healthBreakdown.total;

  int? get prevScore => (prevIncome == null || prevExpense == null)
      ? null
      : breakdownFor(
          income: prevIncome!,
          expense: prevExpense!,
          categories: prevCategories,
          lastMonthExpense: prevPrevExpense,
        ).total;

  String get healthLabel {
    final s = healthScore;
    if (s >= 80) return 'Excellent';
    if (s >= 65) return 'Good';
    if (s >= 50) return 'Fair';
    return 'Needs attention';
  }

  /// % change in spending vs previous month (null when unknown).
  double? get expenseChangePct => (prevExpense == null || prevExpense == 0)
      ? null
      : (expense - prevExpense!) / prevExpense! * 100;

  /// For the current calendar month this extrapolates spending to month end;
  /// for past months it is simply the final balance.
  double get projectedBalance {
    final now = DateTime.now();
    final isCurrentMonth =
        start.year == now.year && start.month == now.month && start.day == 1;
    if (isCurrentMonth) {
      final days = DateTime(now.year, now.month + 1, 0).day;
      return income - (expense / now.day) * days;
    }
    return balance;
  }

  double get totalExpenseForPct => expense <= 0 ? 1 : expense;

  static PeriodStats range(
    List<TransactionItem> all,
    DateTime start,
    DateTime end,
  ) {
    final s = DateTime(start.year, start.month, start.day);
    final e = DateTime(end.year, end.month, end.day);
    double inc = 0, exp = 0;
    final cats = <String, double>{};
    for (final t in all) {
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      if (d.isBefore(s) || d.isAfter(e)) continue;
      if (t.type == TxType.income) {
        inc += t.amount;
      } else {
        exp += t.amount;
        cats[t.category] = (cats[t.category] ?? 0) + t.amount;
      }
    }
    final list = cats.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return PeriodStats(
      start: s,
      end: e,
      income: inc,
      expense: exp,
      categories: list,
    );
  }

  /// Stats for a whole calendar month, including previous-month comparison.
  static PeriodStats month(List<TransactionItem> all, DateTime m) {
    final cur = range(
      all,
      DateTime(m.year, m.month, 1),
      DateTime(m.year, m.month + 1, 0),
    );
    final pm = DateTime(m.year, m.month - 1);
    final prev = range(
      all,
      DateTime(pm.year, pm.month, 1),
      DateTime(pm.year, pm.month + 1, 0),
    );
    final ppm = DateTime(m.year, m.month - 2);
    final prevPrev = range(
      all,
      DateTime(ppm.year, ppm.month, 1),
      DateTime(ppm.year, ppm.month + 1, 0),
    );
    final hasPrev = prev.income > 0 || prev.expense > 0;
    return PeriodStats(
      start: cur.start,
      end: cur.end,
      income: cur.income,
      expense: cur.expense,
      categories: cur.categories,
      prevIncome: hasPrev ? prev.income : null,
      prevExpense: hasPrev ? prev.expense : null,
      prevCategories: hasPrev
          ? prev.categories
          : const <MapEntry<String, double>>[],
      prevPrevExpense: prevPrev.expense > 0 ? prevPrev.expense : null,
    );
  }
}

/// The biggest single expenses between [start] and [end] (default: top 5).
List<TransactionItem> topExpenses(
  List<TransactionItem> all,
  DateTime start,
  DateTime end, {
  int limit = 5,
}) {
  final s = DateTime(start.year, start.month, start.day);
  final e = DateTime(end.year, end.month, end.day);
  final list = all.where((t) {
    if (t.type != TxType.expense) return false;
    final d = DateTime(t.date.year, t.date.month, t.date.day);
    return !d.isBefore(s) && !d.isAfter(e);
  }).toList()..sort((a, b) => b.amount.compareTo(a.amount));
  return list.take(limit).toList();
}

class Totals {
  const Totals(this.income, this.expense);
  final double income;
  final double expense;
}

/// Income / expense for each of the 4 weeks of [month].
List<Totals> weeklyTotals(List<TransactionItem> all, DateTime month) {
  final inc = List<double>.filled(4, 0);
  final exp = List<double>.filled(4, 0);
  for (final t in all) {
    if (!sameMonth(t.date, month)) continue;
    final w = weekOfMonth(t.date);
    if (t.type == TxType.income) {
      inc[w] += t.amount;
    } else {
      exp[w] += t.amount;
    }
  }
  return [for (var i = 0; i < 4; i++) Totals(inc[i], exp[i])];
}

/// Income / expense for each month in [months].
List<Totals> monthlyTotals(List<TransactionItem> all, List<DateTime> months) {
  return [
    for (final m in months)
      () {
        final s = PeriodStats.range(
          all,
          DateTime(m.year, m.month, 1),
          DateTime(m.year, m.month + 1, 0),
        );
        return Totals(s.income, s.expense);
      }(),
  ];
}

/// One slice of the category pie (top 3 categories + "Other").
class PieGroup {
  PieGroup(this.label, this.amount, this.names, this.color);
  final String label;
  final double amount;
  final Set<String> names;
  final Color color;
}

List<PieGroup> pieGroups(PeriodStats s) {
  final cats = s.categories;
  final used = <int>{};

  /// Own colour for each slice: if two slices would get the same colour,
  /// the second one takes the next free colour from the palette.
  Color pick(String name) {
    var c = catColorInt(name);
    if (used.contains(c)) {
      c = [..._catColors.values, ..._sparePalette].firstWhere(
        (x) => !used.contains(x),
        orElse: () => c,
      );
    }
    used.add(c);
    return Color(c);
  }

  final groups = <PieGroup>[
    for (final e in cats.take(3)) PieGroup(e.key, e.value, {e.key}, pick(e.key)),
  ];
  final rest = cats.skip(3).toList();
  if (rest.isNotEmpty) {
    groups.add(
      PieGroup(
        'Other',
        rest.fold(0.0, (s, e) => s + e.value),
        rest.map((e) => e.key).toSet(),
        pick('Other'),
      ),
    );
  }
  return groups;
}

/// Share (0-1) of the last week's spending that went to [names].
double lastWeekShare(
  List<TransactionItem> all,
  DateTime month,
  Set<String> names,
) {
  double total = 0, part = 0;
  for (final t in all) {
    if (t.type != TxType.expense || !sameMonth(t.date, month)) continue;
    if (weekOfMonth(t.date) != 3) continue;
    total += t.amount;
    if (names.contains(t.category)) part += t.amount;
  }
  return total <= 0 ? 0 : part / total;
}

/// Expense records of [names] in [month], grouped by week index (0-3).
Map<int, List<TransactionItem>> recordsByWeek(
  List<TransactionItem> all,
  DateTime month,
  Set<String> names,
) {
  final map = <int, List<TransactionItem>>{};
  final list =
      all
          .where(
            (t) =>
                t.type == TxType.expense &&
                sameMonth(t.date, month) &&
                names.contains(t.category),
          )
          .toList()
        ..sort((a, b) => a.date.compareTo(b.date));
  for (final t in list) {
    map.putIfAbsent(weekOfMonth(t.date), () => []).add(t);
  }
  return map;
}

// ---------------------------------------------------------------------------
// Smart Recommendation (rule-based, built from the user's real transactions)
// Used by the Dashboard and the Alerts page.
// ---------------------------------------------------------------------------

class Recommendation {
  const Recommendation(this.emoji, this.title, this.body);
  final String emoji;
  final String title;
  final String body;
}

Recommendation recommendationFor(PeriodStats s) {
  final label = monthYear(s.start);

  // 1. Nothing recorded yet.
  if (s.income <= 0 && s.expense <= 0) {
    return Recommendation(
      '📝',
      'Start tracking',
      'Add your income and expenses for $label to get personalised tips.',
    );
  }

  // 2. Spending more than earning.
  if (s.expense > s.income) {
    return Recommendation(
      '⚠️',
      'Spending is above income',
      'You spent ${fmtMoney(s.expense - s.income)} more than you earned in '
          '$label. Review your biggest categories first.',
    );
  }

  // 3. One category takes a large share of spending.
  if (s.categories.isNotEmpty) {
    final top = s.categories.first;
    final share = top.value / s.totalExpenseForPct;
    if (share >= 0.4) {
      return Recommendation(
        catEmoji(top.key),
        'Cut back on ${top.key}',
        '${top.key} makes up ${(share * 100).round()}% of your spending '
            '(${fmtMoney(top.value)}) in $label. Consider setting a lower '
            'budget for it.',
      );
    }
  }

  // 4. Spending is rising compared with last month.
  final change = s.expenseChangePct;
  if (change != null && change > 10) {
    return Recommendation(
      '📈',
      'Spending is rising',
      'Your spending is up ${change.round()}% compared with last month. '
          'Check which categories grew the most.',
    );
  }

  // 5. Healthy.
  final saved = (s.savedPct * 100).round();
  return Recommendation(
    "✅",
    "You're on track",
    'You kept $saved% of your income in $label. Keep it up!',
  );
}