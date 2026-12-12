enum TxType { income, expense }

enum SortOption {
  dateNewest('Date, newest first'),
  dateOldest('Date, oldest first'),
  amountHigh('Amount, high to low'),
  amountLow('Amount, low to high');

  final String label;
  const SortOption(this.label);
}

const Map<String, String> kCategoryEmoji = {
  'Food': '🍜',
  'Shopping': '🛍️',
  'Transport': '🚌',
  'Bills': '🧾',
  'Personal Care': '🧴',
  'Entertainment': '🎬',
  'Health': '💊',
  'Income': '💰',
  'Split': '✂️',
};


final Map<String, String> kExtraCategoryEmoji = {};

const List<String> kExpenseCategories = [
  'Food',
  'Shopping',
  'Transport',
  'Bills',
  'Personal Care',
  'Entertainment',
  'Health',
  'Education',
];


const List<String> kPaymentMethods = ['E-wallet', 'Cash', 'Card', 'Bank transfer'];

class TransactionItem {
  final String id;
  final String title;
  final String category;
  final double amount;
  final TxType type;
  final DateTime date;
  final String paymentMethod;
  final String? paymentMethodId;

  final String? receiptPath;


  final String? splitGroupId;

  final String? splitTitle;


  final List<TransactionItem> splitParts;

  const TransactionItem({
    required this.id,
    required this.title,
    required this.category,
    required this.amount,
    required this.type,
    required this.date,
    required this.paymentMethod,
    this.paymentMethodId,
    this.receiptPath,
    this.splitGroupId,
    this.splitTitle,
    this.splitParts = const [],
  });

  bool get isSplit => splitParts.isNotEmpty;

  TransactionItem copyWith({
    String? id,
    String? paymentMethodId,
    String? splitGroupId,
  }) =>
      TransactionItem(
        id: id ?? this.id,
        title: title,
        category: category,
        amount: amount,
        type: type,
        date: date,
        paymentMethod: paymentMethod,
        paymentMethodId: paymentMethodId ?? this.paymentMethodId,
        receiptPath: receiptPath,
        splitGroupId: splitGroupId ?? this.splitGroupId,
        splitTitle: splitTitle,
        splitParts: splitParts,
      );

  String get emoji =>
      kExtraCategoryEmoji[category] ?? kCategoryEmoji[category] ?? '📦';
}

final _legacySplitId = RegExp(r'^(\d+)_\d+$');

String? _groupKey(TransactionItem t) {
  if (t.splitGroupId != null && t.splitGroupId!.isNotEmpty) {
    return t.splitGroupId;
  }
  final m = _legacySplitId.firstMatch(t.id);
  return m == null ? null : 'legacy_${m.group(1)}';
}


List<TransactionItem> groupSplitLines(List<TransactionItem> lines) {
  final groups = <String, List<TransactionItem>>{};
  for (final t in lines) {
    final k = _groupKey(t);
    if (k != null) groups.putIfAbsent(k, () => []).add(t);
  }

  final out = <TransactionItem>[];
  final done = <String>{};
  for (final t in lines) {
    final k = _groupKey(t);
    final parts = k == null ? null : groups[k];
    if (k == null || parts == null || parts.length < 2) {
      out.add(t);
      continue;
    }
    if (!done.add(k)) continue;

    final sorted = [...parts]..sort((a, b) => a.id.compareTo(b.id));
    final first = sorted.first;
    final sameTitle = sorted.every((p) => p.title == first.title);
    out.add(TransactionItem(
      id: first.splitGroupId ?? first.id,
      title: first.splitTitle ??
          (sameTitle ? first.title : 'Split transaction'),
      category: first.category,
      amount: sorted.fold<double>(0, (s, p) => s + p.amount),
      type: first.type,
      date: first.date,
      paymentMethod: first.paymentMethod,
      paymentMethodId: first.paymentMethodId,
      receiptPath: first.receiptPath,
      splitGroupId: first.splitGroupId,
      splitTitle: first.splitTitle,
      splitParts: sorted,
    ));
  }
  return out;
}