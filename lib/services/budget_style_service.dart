import 'dart:math' as math;

import '../models/budget.dart';
import '../models/onboarding_profile.dart';
import '../models/recurring_transaction.dart' show currencySymbol, formatMoney;
import '../models/transaction_item.dart';
import 'budget_store.dart';
import 'onboarding_repository.dart';
import 'preferences_store.dart';
import 'transaction_repository.dart';


enum BudgetStyle { rule503020, zeroBased, payYourselfFirst, envelope }

extension BudgetStyleX on BudgetStyle {
  String get title => switch (this) {
        BudgetStyle.rule503020 => '50 / 30 / 20 Rule',
        BudgetStyle.zeroBased => 'Zero-Based Budgeting',
        BudgetStyle.payYourselfFirst => 'Pay Yourself First',
        BudgetStyle.envelope => 'Envelope Method',
      };

  String get tagline => switch (this) {
        BudgetStyle.rule503020 => '50% needs · 30% wants · 20% savings',
        BudgetStyle.zeroBased => 'Give every bit of income a job',
        BudgetStyle.payYourselfFirst => 'Save first, spend what is left',
        BudgetStyle.envelope => 'A fixed amount per category. Empty = stop',
      };

  String get emoji => switch (this) {
        BudgetStyle.rule503020 => '🥧',
        BudgetStyle.zeroBased => '🎯',
        BudgetStyle.payYourselfFirst => '🐷',
        BudgetStyle.envelope => '✉️',
      };

  /// Finds the style from the saved title (unknown titles -> 50/30/20).
  static BudgetStyle fromName(String name) {
    for (final s in BudgetStyle.values) {
      if (s.title == name) return s;
    }
    return BudgetStyle.rule503020;
  }
}

/// Numbers for the 50 / 30 / 20 header and alerts.
class RuleMetrics {
  final double income;
  final double needsCap;
  final double wantsCap;
  final double savingsTarget;
  final double needsSpent;
  final double wantsSpent;

  const RuleMetrics({
    required this.income,
    required this.needsCap,
    required this.wantsCap,
    required this.savingsTarget,
    required this.needsSpent,
    required this.wantsSpent,
  });

  /// Money not spent yet this month (what is still available for savings).
  double get left => income - needsSpent - wantsSpent;
}


class BudgetStyleService {
  BudgetStyleService._();

  static const int needsPercent = 50;
  static const int wantsPercent = 30;
  static const int savingsRulePercent = 20;

  static BudgetStyle get current =>
      BudgetStyleX.fromName(PreferencesStore.budgetStyle.value);

  static String monthKey([DateTime? date]) {
    final d = date ?? DateTime.now();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}';
  }

  // ----------------------------------------------------------------
  // INCOME
  // ----------------------------------------------------------------

  static double _sumThisMonth(TxType type) {
    final (from, to) =
        BudgetStore.periodRange(BudgetPeriod.monthly, DateTime.now());
    var total = 0.0;
    for (final t in TransactionRepository.instance.items) {
      if (t.type != type) continue;
      if (t.date.isBefore(from) || !t.date.isBefore(to)) continue;
      total += t.amount;
    }
    return total;
  }

  static double incomeLoggedThisMonth() => _sumThisMonth(TxType.income);

  static double expensesThisMonth() => _sumThisMonth(TxType.expense);

  static double? plannedIncome() {
    final v = OnboardingRepository.instance.profile?.monthlyIncome;
    return (v != null && v > 0) ? v : null;
  }


  static double? monthlyIncome() {
    final v = math.max(plannedIncome() ?? 0, incomeLoggedThisMonth());
    return v > 0 ? v : null;
  }

  /// Saves the planned monthly income into the onboarding profile.
  static Future<void> saveMonthlyIncome(double amount) async {
    final p = OnboardingRepository.instance.profile;
    await OnboardingRepository.instance.save(OnboardingProfile(
      completed: p?.completed ?? true,
      role: p?.role ?? PreferencesStore.role.value,
      incomeTypes: p?.incomeTypes ?? const [],
      checkFrequency: p?.checkFrequency ?? '',
      leftoverHabit: p?.leftoverHabit ?? '',
      challenge: p?.challenge ?? '',
      goal: p?.goal ?? '',
      monthlyIncome: amount,
      incomeDay: p?.incomeDay,
      currency: p?.currency ?? PreferencesStore.currency.value,
      theme: p?.theme ?? PreferencesStore.theme.value,
      budgetingStyle: p?.budgetingStyle ?? PreferencesStore.budgetStyle.value,
    ));
  }

  // ----------------------------------------------------------------
  // NEEDS / WANTS  (50 / 30 / 20)
  // ----------------------------------------------------------------

  static const _needWords = [
    'food', 'grocer', 'transport', 'bill', 'rent', 'educat', 'tuition',
    'fee', 'health', 'medic', 'utilit', 'insurance', 'phone', 'internet',
    'loan', 'petrol', 'fuel', 'parking', 'toll', 'household',
  ];


  static BudgetGroup defaultGroupFor(String category) {
    final c = category.toLowerCase();
    return _needWords.any(c.contains) ? BudgetGroup.need : BudgetGroup.want;
  }

  static BudgetGroup groupOfBudget(Budget b) =>
      b.group ?? defaultGroupFor(b.category);

  static double monthlyAmount(Budget b) => b.amount * b.period.monthlyFactor;

  /// Sum of the budgets (per month) of one group.
  static double budgetedByGroup(BudgetGroup g, {String? excludeId}) {
    var total = 0.0;
    for (final b in BudgetStore.instance.items) {
      if (b.id == excludeId) continue;
      if (groupOfBudget(b) == g) total += monthlyAmount(b);
    }
    return total;
  }

  /// Null when there is no income yet.
  static RuleMetrics? rule503020() {
    final income = monthlyIncome();
    if (income == null) return null;

    // Category -> group chosen on a budget (everything else uses the name).
    final chosen = <String, BudgetGroup>{
      for (final b in BudgetStore.instance.items)
        if (b.group != null) b.category.trim().toLowerCase(): b.group!,
    };

    final (from, to) =
        BudgetStore.periodRange(BudgetPeriod.monthly, DateTime.now());
    var needs = 0.0, wants = 0.0;
    for (final t in TransactionRepository.instance.items) {
      if (t.type != TxType.expense) continue;
      if (t.date.isBefore(from) || !t.date.isBefore(to)) continue;
      final group = chosen[t.category.trim().toLowerCase()] ??
          defaultGroupFor(t.category);
      if (group == BudgetGroup.need) {
        needs += t.amount;
      } else {
        wants += t.amount;
      }
    }

    return RuleMetrics(
      income: income,
      needsCap: income * needsPercent / 100,
      wantsCap: income * wantsPercent / 100,
      savingsTarget: income * savingsRulePercent / 100,
      needsSpent: needs,
      wantsSpent: wants,
    );
  }

  // ----------------------------------------------------------------
  // ZERO-BASED
  // ----------------------------------------------------------------

  /// All budgets added up as a per-month amount.
  static double assignedMonthly({String? excludeId}) {
    var total = 0.0;
    for (final b in BudgetStore.instance.items) {
      if (b.id == excludeId) continue;
      total += monthlyAmount(b);
    }
    return total;
  }

  // ----------------------------------------------------------------
  // PAY YOURSELF FIRST
  // ----------------------------------------------------------------

  static int get savingsPercent => PreferencesStore.savingsPercent.value;

  static double? savingsTarget() {
    final income = monthlyIncome();
    return income == null ? null : income * savingsPercent / 100;
  }

  static bool get savedThisMonth =>
      PreferencesStore.savedMonths.value.contains(monthKey());

  // ----------------------------------------------------------------
  // For the Budget Assistant
  // ----------------------------------------------------------------

  static String summaryForAssistant() {
    final s = current;
    final sym = currencySymbol();
    String m(double v) => '$sym ${formatMoney(v)}';

    final out = StringBuffer('Budgeting style: ${s.title}.');
    final income = monthlyIncome();
    if (income != null) out.write(' Monthly income ${m(income)}.');

    switch (s) {
      case BudgetStyle.rule503020:
        {
          final r = rule503020();
          if (r != null) {
            out.write(' Needs spent ${m(r.needsSpent)} of ${m(r.needsCap)} '
                '(50% cap). Wants spent ${m(r.wantsSpent)} of ${m(r.wantsCap)} '
                '(30% cap). Savings target ${m(r.savingsTarget)} (20%), '
                '${m(r.left)} not spent yet.');
          }
        }
      case BudgetStyle.zeroBased:
        {
          if (income != null) {
            final left = income - assignedMonthly();
            out.write(' Budgets add up to ${m(assignedMonthly())}; '
                '${left >= 0 ? '${m(left)} still unassigned' : '${m(-left)} over-assigned'}. '
                'Goal: assign every bit of income (left to assign = 0).');
          }
        }
      case BudgetStyle.payYourselfFirst:
        {
          final target = savingsTarget();
          if (target != null && income != null) {
            out.write(' Savings first: $savingsPercent% = ${m(target)} '
                '(${savedThisMonth ? 'already set aside' : 'not set aside yet'}). '
                'Spendable ${m(income - target)}.');
          }
        }
      case BudgetStyle.envelope:
        out.write(' Each budget is a fixed envelope. When one is empty, '
            'suggest moving money from an envelope with room left.');
    }
    return out.toString();
  }
}
