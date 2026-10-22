import 'transaction_item.dart';

/// One category the user can pick for a transaction.
///
/// Transactions store the category NAME (a String), so renaming a category
/// does not change transactions that were saved before.
class TxCategory {
  final String id;
  final String name;
  final TxType type; // TxType.expense or TxType.income
  final String emoji;

  /// Words used to guess this category from a note, e.g. "grab" -> Transport.
  final List<String> keywords;

  const TxCategory({
    required this.id,
    required this.name,
    required this.type,
    this.emoji = '📦',
    this.keywords = const [],
  });

  TxCategory copyWith({
    String? name,
    TxType? type,
    String? emoji,
    List<String>? keywords,
  }) {
    return TxCategory(
      id: id,
      name: name ?? this.name,
      type: type ?? this.type,
      emoji: emoji ?? this.emoji,
      keywords: keywords ?? this.keywords,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'type': type == TxType.income ? 'income' : 'expense',
      'emoji': emoji,
      'keywords': keywords,
    };
  }

  factory TxCategory.fromMap(Map<String, dynamic> map, {required String id}) {
    return TxCategory(
      id: id,
      name: map['name'] as String? ?? 'Other',
      type: map['type'] == 'income' ? TxType.income : TxType.expense,
      emoji: map['emoji'] as String? ?? '📦',
      keywords:
          (map['keywords'] as List?)?.map((e) => e.toString()).toList() ??
              const [],
    );
  }
}
