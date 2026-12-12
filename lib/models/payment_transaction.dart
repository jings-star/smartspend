class PaymentTransaction {
  final String id;
  final String methodId;
  final String title;
  final double amount;
  final DateTime date;
  final bool isIncome;

  const PaymentTransaction({
    required this.id,
    required this.methodId,
    required this.title,
    required this.amount,
    required this.date,
    this.isIncome = false,
  });
}
