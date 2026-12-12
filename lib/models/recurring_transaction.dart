import 'package:flutter/material.dart';

import '../services/category_store.dart';
import '../services/preferences_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

enum RecurringType { expense, income }

enum Frequency { daily, weekly, monthly, yearly }

extension FrequencyX on Frequency {
  String get label => switch (this) {
        Frequency.daily => 'Daily',
        Frequency.weekly => 'Weekly',
        Frequency.monthly => 'Monthly',
        Frequency.yearly => 'Yearly',
      };
}

const expenseCategories = [
  'Entertainment',
  'Bills',
  'Housing',
  'Food',
  'Shopping',
  'Transport',
  'Education',
  'Health',
  'Insurance',
  'Other',
];
const incomeCategories = [
  'Salary',
  'Allowance',
  'Scholarship',
  'Freelance',
  'Pocket Money',
  'Other',
];

class CategoryStyle {
  final IconData icon;
  final Color tint;
  final Color ink;
  const CategoryStyle(this.icon, this.tint, this.ink);
}

CategoryStyle categoryStyleFor(String category) {
  switch (category) {
    case 'Entertainment':
      return CategoryStyle(
          Icons.movie_outlined, AppTheme.resolveColor(AppColors.goldTint), AppTheme.resolveColor(AppColors.gold));
    case 'Bills':
      return CategoryStyle(
          Icons.lightbulb_outline, AppTheme.resolveColor(AppColors.terracottaTint),
          AppTheme.resolveColor(AppColors.terracottaDark));
    case 'Housing':
      return CategoryStyle(
          Icons.home_outlined, AppTheme.resolveColor(AppColors.sageTint), AppTheme.resolveColor(AppColors.sage));
    case 'Food':
      return CategoryStyle(
          Icons.restaurant_outlined, AppTheme.resolveColor(AppColors.coralTint), AppTheme.resolveColor(AppColors.coral));
    case 'Shopping':
      return CategoryStyle(Icons.shopping_bag_outlined,
          AppTheme.resolveColor(AppColors.terracottaTint), AppTheme.resolveColor(AppColors.terracottaDark));
    case 'Transport':
      return CategoryStyle(Icons.directions_bus_outlined,
          AppTheme.resolveColor(AppColors.sageTint), AppTheme.resolveColor(AppColors.sage));
    case 'Education':
      return CategoryStyle(
          Icons.school_outlined, AppTheme.resolveColor(AppColors.goldTint), AppTheme.resolveColor(AppColors.gold));
    case 'Health':
      return CategoryStyle(
          Icons.favorite_border, AppTheme.resolveColor(AppColors.coralTint), AppTheme.resolveColor(AppColors.coral));
    case 'Insurance':
      return CategoryStyle(Icons.shield_outlined,
          AppTheme.resolveColor(AppColors.terracottaTint), AppTheme.resolveColor(AppColors.terracottaDark));
    case 'Salary':
    case 'Allowance':
    case 'Scholarship':
    case 'Freelance':
    case 'Pocket Money':
      return CategoryStyle(Icons.account_balance_wallet_outlined,
          AppTheme.resolveColor(AppColors.sageTint), AppTheme.resolveColor(AppColors.sage));
    default:
      return CategoryStyle(CategoryStore.instance.iconFor(category),
          AppTheme.resolveColor(AppColors.backgroundDeep), AppTheme.resolveColor(AppColors.textMuted));
  }
}

class RecurringTransaction {
  final String id;
  final String name;
  final double amount;
  final RecurringType type;
  final Frequency frequency;
  final String category;
  final DateTime startDate;

  final String paymentMethod;

  final String? paymentMethodId;
  final String notes;
  final bool active;
  final bool remind;


  final DateTime? lastGenerated;

  const RecurringTransaction({
    required this.id,
    required this.name,
    required this.amount,
    required this.type,
    required this.frequency,
    required this.category,
    required this.startDate,
    this.paymentMethod = '',
    this.paymentMethodId,
    this.notes = '',
    this.active = true,
    this.remind = true,
    this.lastGenerated,
  });

  RecurringTransaction copyWith({
    String? name,
    double? amount,
    RecurringType? type,
    Frequency? frequency,
    String? category,
    DateTime? startDate,
    String? paymentMethod,
    String? paymentMethodId,
    String? notes,
    bool? active,
    bool? remind,
    DateTime? lastGenerated,
  }) {
    return RecurringTransaction(
      id: id,
      name: name ?? this.name,
      amount: amount ?? this.amount,
      type: type ?? this.type,
      frequency: frequency ?? this.frequency,
      category: category ?? this.category,
      startDate: startDate ?? this.startDate,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paymentMethodId: paymentMethodId ?? this.paymentMethodId,
      notes: notes ?? this.notes,
      active: active ?? this.active,
      remind: remind ?? this.remind,
      lastGenerated: lastGenerated ?? this.lastGenerated,
    );
  }

  DateTime get _startDay =>
      DateTime(startDate.year, startDate.month, startDate.day);

  DateTime occurrence(int n) {
    final s = _startDay;
    return switch (frequency) {
      Frequency.daily => DateTime(s.year, s.month, s.day + n),
      Frequency.weekly => DateTime(s.year, s.month, s.day + 7 * n),
      Frequency.monthly => _addMonths(s, n),
      Frequency.yearly => _addMonths(s, 12 * n),
    };
  }

  int _indexOnOrAfter(DateTime day) {
    final s = _startDay;
    if (!day.isAfter(s)) return 0;

    final days = DateTime.utc(day.year, day.month, day.day)
        .difference(DateTime.utc(s.year, s.month, s.day))
        .inDays;
    var n = switch (frequency) {
      Frequency.daily => days,
      Frequency.weekly => days ~/ 7,
      Frequency.monthly => (day.year - s.year) * 12 + day.month - s.month,
      Frequency.yearly => day.year - s.year,
    };
    if (n < 0) n = 0;

    while (occurrence(n).isBefore(day)) {
      n++;
    }
    while (n > 0 && !occurrence(n - 1).isBefore(day)) {
      n--;
    }
    return n;
  }


  List<DateTime> dueDatesUpTo(DateTime today, {int max = 366}) {
    var from = _startDay;
    final last = lastGenerated;
    if (last != null) {
      final after = DateTime(last.year, last.month, last.day + 1);
      if (after.isAfter(from)) from = after;
    }

    final out = <DateTime>[];
    var n = _indexOnOrAfter(from);
    while (out.length < max) {
      final d = occurrence(n++);
      if (d.isAfter(today)) break;
      out.add(d);
    }
    return out;
  }

  DateTime get nextDue {
    final now = DateTime.now();
    var from = DateTime(now.year, now.month, now.day);
    final last = lastGenerated;
    if (last != null) {
      final after = DateTime(last.year, last.month, last.day + 1);
      if (after.isAfter(from)) from = after;
    }
    return occurrence(_indexOnOrAfter(from));
  }

  int get daysUntilDue {
    final now = DateTime.now();
    final today = DateTime.utc(now.year, now.month, now.day);
    final due = nextDue;
    return DateTime.utc(due.year, due.month, due.day).difference(today).inDays;
  }

  double get monthlyAmount => switch (frequency) {
        Frequency.daily => amount * 365 / 12,
        Frequency.weekly => amount * 52 / 12,
        Frequency.monthly => amount,
        Frequency.yearly => amount / 12,
      };
}

DateTime _addMonths(DateTime d, int n) {
  final total = d.month - 1 + n;
  final year = d.year + total ~/ 12;
  final month = total % 12 + 1;
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, d.day > lastDay ? lastDay : d.day);
}



const _months = [
  'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
  'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
];

String shortDate(DateTime d) => '${d.day} ${_months[d.month - 1]}';

String formField(DateTime d) =>
    '${d.year} / ${d.month.toString().padLeft(2, '0')} / ${d.day.toString().padLeft(2, '0')}';

String formatMoney(double v) {
  final parts = v.toStringAsFixed(2).split('.');
  final whole = parts[0].replaceAllMapped(
    RegExp(r'\B(?=(\d{3})+(?!\d))'),
    (_) => ',',
  );
  return '$whole.${parts[1]}';
}


String currencySymbol() {
  const symbols = {
    'MYR': 'RM',
    'USD': r'$',
    'SGD': r'$',
    'JPY': '¥',
    'EUR': '€',
    'GBP': '£',
    'THB': '฿',
    'IDR': 'Rp',
    'AUD': r'A$',
  };
  final code = PreferencesStore.currency.value;
  return symbols[code] ?? code;
}