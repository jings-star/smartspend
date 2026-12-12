import '../models/transaction_item.dart';
import 'ai_service.dart';


const String kDebtCategory = 'Loan Repayment';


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
