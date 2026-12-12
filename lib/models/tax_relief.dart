import 'package:cloud_firestore/cloud_firestore.dart';

class TaxReliefType {
  final String id;
  final String name;
  final String emoji;

  final double? cap;

  final String hint;

  final bool isRebate;

  final Set<int>? onlyYears;

  const TaxReliefType({
    required this.id,
    required this.name,
    required this.emoji,
    required this.hint,
    this.cap,
    this.isRebate = false,
    this.onlyYears,
  });

  bool validIn(int year) => onlyYears == null || onlyYears!.contains(year);
}

class TaxRecord {
  final String id;
  final String? transactionId;
  final String reliefId;
  final String title;
  final double amount;
  final DateTime date;

  const TaxRecord({
    required this.id,
    required this.reliefId,
    required this.title,
    required this.amount,
    required this.date,
    this.transactionId,
  });

  int get year => date.year;

  Map<String, dynamic> toMap() => {
        'transactionId': transactionId,
        'reliefId': reliefId,
        'title': title,
        'amount': amount,
        'date': Timestamp.fromDate(date),
      };

  factory TaxRecord.fromMap(String id, Map<String, dynamic> map) {
    final d = map['date'];
    return TaxRecord(
      id: id,
      transactionId: map['transactionId'] as String?,
      reliefId: map['reliefId'] as String? ?? '',
      title: map['title'] as String? ?? '',
      amount: (map['amount'] as num?)?.toDouble() ?? 0,
      date: d is Timestamp ? d.toDate() : DateTime.now(),
    );
  }
}

/// tax setting - history...
class TaxYearSettings {
  final double? incomeOverride;

  final double taxPaid;

  const TaxYearSettings({this.incomeOverride, this.taxPaid = 0});

  Map<String, dynamic> toMap() => {
        'incomeOverride': incomeOverride,
        'taxPaid': taxPaid,
      };

  factory TaxYearSettings.fromMap(Map<String, dynamic> m) => TaxYearSettings(
        incomeOverride: (m['incomeOverride'] as num?)?.toDouble(),
        taxPaid: (m['taxPaid'] as num?)?.toDouble() ?? 0,
      );
}
