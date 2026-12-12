import 'transaction_item.dart';


class TxCategory {
  final String id;
  final String name;
  final TxType type;
  final String emoji;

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
