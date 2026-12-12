enum PaymentType { ewallet, card, bank, cash }

class PaymentMethod {
  final String id;
  final PaymentType type;

  final String title;

  final String? holderName;
  final String? bankName;

  final String? cardLast4;

  final bool isDefault;
  final int transactionCount;
  final double totalAmount;

  final double? monthlyLimit;

  const PaymentMethod({
    required this.id,
    required this.type,
    required this.title,
    this.holderName,
    this.bankName,
    this.cardLast4,
    this.isDefault = false,
    this.transactionCount = 0,
    this.totalAmount = 0,
    this.monthlyLimit,
  });


  Map<String, dynamic> toMap() {
    return {
      'type': type.name,
      'title': title,
      'holderName': holderName,
      'bankName': bankName,
      'cardLast4': cardLast4,
      'isDefault': isDefault,
      'monthlyLimit': monthlyLimit,
    };
  }

  factory PaymentMethod.fromMap(String id, Map<String, dynamic> map) {
    return PaymentMethod(
      id: id,
      type: PaymentType.values.firstWhere(
        (t) => t.name == map['type'],
        orElse: () => PaymentType.cash,
      ),
      title: map['title'] as String? ?? 'Payment method',
      holderName: map['holderName'] as String?,
      bankName: map['bankName'] as String?,
      cardLast4: map['cardLast4'] as String?,
      isDefault: map['isDefault'] as bool? ?? false,
      transactionCount: (map['transactionCount'] as num?)?.toInt() ?? 0,
      totalAmount: (map['totalAmount'] as num?)?.toDouble() ?? 0,
      monthlyLimit: (map['monthlyLimit'] as num?)?.toDouble(),
    );
  }


  bool get isIncome => type == PaymentType.bank;


  double? get limitUsage {
    final limit = monthlyLimit;
    if (isIncome || limit == null || limit <= 0) return null;
    return totalAmount / limit;
  }

  bool get isOverLimit => (limitUsage ?? 0) > 1;

  bool get isNearLimit {
    final usage = limitUsage ?? 0;
    return usage >= 0.8 && usage <= 1;
  }

  PaymentMethod copyWith({
    bool? isDefault,
    int? transactionCount,
    double? totalAmount,
  }) {
    return PaymentMethod(
      id: id,
      type: type,
      title: title,
      holderName: holderName,
      bankName: bankName,
      cardLast4: cardLast4,
      isDefault: isDefault ?? this.isDefault,
      transactionCount: transactionCount ?? this.transactionCount,
      totalAmount: totalAmount ?? this.totalAmount,
      monthlyLimit: monthlyLimit,
    );
  }
}
