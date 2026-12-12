enum BudgetPeriod { weekly, monthly, yearly }

extension BudgetPeriodX on BudgetPeriod {
  String get label => switch (this) {
        BudgetPeriod.weekly => 'Weekly',
        BudgetPeriod.monthly => 'Monthly',
        BudgetPeriod.yearly => 'Yearly',
      };

  double get monthlyFactor => switch (this) {
        BudgetPeriod.weekly => 52 / 12,
        BudgetPeriod.monthly => 1,
        BudgetPeriod.yearly => 1 / 12,
      };
}

enum BudgetStatus { safe, warning, over }

/// 50 / 30 / 20 budgeting style.
enum BudgetGroup { need, want }

extension BudgetGroupX on BudgetGroup {
  String get label => this == BudgetGroup.need ? 'Needs' : 'Wants';
}

///  "alert at" percentages
const budgetAlertThresholds = [50, 70, 80, 90];
const defaultBudgetAlertThreshold = 90;

class Budget {
  final String id;
  final String category;
  final double amount;
  final BudgetPeriod period;
  final double spent;
  final bool alertEnabled;

  final int alertThreshold;

  final List<double>? weeklySplit;

  final BudgetGroup? group;

  const Budget({
    required this.id,
    required this.category,
    required this.amount,
    this.period = BudgetPeriod.monthly,
    this.spent = 0,
    this.alertEnabled = true,
    this.alertThreshold = defaultBudgetAlertThreshold,
    this.weeklySplit,
    this.group,
  });

  Budget copyWith({
    String? category,
    double? amount,
    BudgetPeriod? period,
    double? spent,
    bool? alertEnabled,
    int? alertThreshold,
    List<double>? weeklySplit,
    BudgetGroup? group,
  }) {
    return Budget(
      id: id,
      category: category ?? this.category,
      amount: amount ?? this.amount,
      period: period ?? this.period,
      spent: spent ?? this.spent,
      alertEnabled: alertEnabled ?? this.alertEnabled,
      alertThreshold: alertThreshold ?? this.alertThreshold,
      weeklySplit: weeklySplit ?? this.weeklySplit,
      group: group ?? this.group,
    );
  }

  double get progress => amount <= 0 ? 0 : spent / amount;

  int get percent => (progress * 100).round();

  BudgetStatus get status {
    if (progress > 1) return BudgetStatus.over;
    if (alertEnabled && progress >= alertThreshold / 100) {
      return BudgetStatus.warning;
    }
    return BudgetStatus.safe;
  }
}