import '../models/transaction_item.dart';
import 'ai_service.dart';

/// Category whose total counts as "debt payments" for working adults.
/// OnboardingDefaults creates it for them (and for students who want to
/// pay off debt).
const String kDebtCategory = 'Loan Repayment';

/// Works out this month's figures from the user's transactions.
///
///   final input = buildProfileInput(TransactionRepository.instance.items);
///
/// - income / expenses : sums of this calendar month
/// - savings           : what was left over (income - expenses, never below 0).
///                       Transactions have no "saved" type yet, so this is the
///                       best estimate. Replace it if you track goal deposits.
/// - debtPayments      : this month's expenses in [kDebtCategory]
/// - emergencyFund     : not tracked anywhere yet; pass it in when you have it.
///                       null means the server skips that metric.
ProfileInput buildProfileInput(
  List<TransactionItem> items, {
  DateTime? now,
  double? emergencyFund,
}) {
  final today = now ?? DateTime.now();
  final thisMonth = items.where(
    (t) => t.date.year == today.year && t.date.month == today.month,
  );

  var income = 0.0;
  var expenses = 0.0;
  var debt = 0.0;
  var expenseCount = 0;
  final byCategory = <String, double>{};

  for (final t in thisMonth) {
    if (t.type == TxType.income) {
      income += t.amount;
      continue;
    }
    expenses += t.amount;
    expenseCount++;
    byCategory[t.category] = (byCategory[t.category] ?? 0) + t.amount;
    if (t.category.trim().toLowerCase() == kDebtCategory.toLowerCase()) {
      debt += t.amount;
    }
  }

  return ProfileInput(
    monthlyIncome: income,
    monthlyExpenses: expenses,
    monthlySavings: income > expenses ? income - expenses : 0,
    debtPayments: debt,
    emergencyFund: emergencyFund,
    categorySpend: byCategory,
    expenseCount: expenseCount,
  );
}
