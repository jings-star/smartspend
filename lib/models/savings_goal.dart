import 'package:flutter/material.dart';
import '../services/category_store.dart';


class GoalCategory {
  final String name;
  final String emoji;
  const GoalCategory(this.name, this.emoji);

  static const GoalCategory fallback = GoalCategory('Other', '📦');

  static const List<Color> _tints = [
    Color(0xFFEBDCD3),
    Color(0xFFDDE6F3),
    Color(0xFFDDEBE0),
    Color(0xFFE4DDF3),
    Color(0xFFF1E4C3),
    Color(0xFFF5DCD3),
  ];

  Color get tint {
    var h = 0;
    for (final c in name.toLowerCase().codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return _tints[h % _tints.length];
  }

  static List<GoalCategory> get values {
    final store = CategoryStore.instance;
    final list = [
      for (final c in store.list(true))
        GoalCategory(c.name, store.emojiFor(c.name)),
    ];
    return list.isEmpty ? [fallback] : list;
  }


  static GoalCategory fromStored({String? name, String? emoji}) {
    final all = values;
    if (name != null && name.isNotEmpty) {
      for (final c in all) {
        if (c.name.toLowerCase() == name.toLowerCase()) return c;
      }
    }
    if (emoji != null && emoji.isNotEmpty) {
      for (final c in all) {
        if (c.emoji == emoji) return c;
      }
    }

    final label = (name == null || name.isEmpty)
        ? fallback.name
        : name[0].toUpperCase() + name.substring(1);
    return GoalCategory(label, (emoji == null || emoji.isEmpty) ? fallback.emoji : emoji);
  }

  @override
  bool operator ==(Object other) =>
      other is GoalCategory &&
      other.name.toLowerCase() == name.toLowerCase();

  @override
  int get hashCode => name.toLowerCase().hashCode;
}

class SavingsGoal {
  final String id;
  final String name;
  final GoalCategory category;
  final double target;
  final double saved;
  final DateTime targetDate;
  final DateTime? completedDate;

  const SavingsGoal({
    required this.id,
    required this.name,
    required this.category,
    required this.target,
    required this.saved,
    required this.targetDate,
    this.completedDate,
  });

  bool get isCompleted => saved >= target;

  double get progress =>
      target <= 0 ? 0 : (saved / target).clamp(0.0, 1.0).toDouble();

  double get remaining =>
      (target - saved).clamp(0.0, double.infinity).toDouble();

  int get monthsLeft {
    final now = DateTime.now();
    final m = (targetDate.year - now.year) * 12 + targetDate.month - now.month;
    return m < 1 ? 1 : m;
  }

  double get monthlyNeeded => remaining / monthsLeft;

  SavingsGoal copyWith({
    String? name,
    GoalCategory? category,
    double? target,
    double? saved,
    DateTime? targetDate,
    DateTime? completedDate,
  }) => SavingsGoal(
    id: id,
    name: name ?? this.name,
    category: category ?? this.category,
    target: target ?? this.target,
    saved: saved ?? this.saved,
    targetDate: targetDate ?? this.targetDate,
    completedDate: completedDate ?? this.completedDate,
  );
}

const _mon = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

String fmtMonthYear(DateTime d) => '${_mon[d.month - 1]} ${d.year}';

String fmtDate(DateTime d) => '${d.day} ${_mon[d.month - 1]} ${d.year}';

String fmtRm(double v) {
  final whole = v == v.roundToDouble();
  final s = whole ? v.toStringAsFixed(0) : v.toStringAsFixed(2);
  final parts = s.split('.');
  final intPart = parts[0].replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]},',
  );
  return 'RM$intPart${parts.length > 1 ? '.${parts[1]}' : ''}';
}