import '../models/tax_relief.dart';
import '../models/transaction_item.dart';
import 'tax_relief_repository.dart';
import 'tax_relief_rules.dart';

/// One relief the user has recorded in a year (used by the dashboard card
/// and the report PDF).
class TaxReliefRow {
  final TaxReliefType relief;

  /// Everything the user recorded under this relief (before the cap).
  final double recorded;

  /// What actually counts after the yearly cap.
  final double counted;

  const TaxReliefRow({
    required this.relief,
    required this.recorded,
    required this.counted,
  });

  double? get cap => relief.cap;

  /// RM still available under the cap. null = no fixed limit.
  double? get remaining {
    final c = relief.cap;
    if (c == null) return null;
    final left = c - recorded;
    return left < 0 ? 0 : left;
  }

  /// 0.0 - 1.0 (1.0 when there is no cap and something is recorded).
  double get progress {
    final c = relief.cap;
    if (c == null) return recorded > 0 ? 1.0 : 0.0;
    if (c <= 0) return 0;
    return (recorded / c).clamp(0.0, 1.0).toDouble();
  }
}

/// Everything the dashboard card and the report need for ONE tax year.
///
/// It uses the same steps as the Tax Relief Planner screen (income from the
/// year's income transactions unless the user typed an override, then
/// TaxRules.calculate), so the numbers always match the planner.
class TaxSummary {
  final int year;
  final TaxResult result;

  /// True when the user typed the income in the planner settings.
  final bool incomeIsManual;

  /// Reliefs with something recorded, biggest first.
  final List<TaxReliefRow> used;

  /// Reliefs valid in [year] that have nothing recorded yet.
  final List<TaxReliefType> unused;

  const TaxSummary({
    required this.year,
    required this.result,
    required this.incomeIsManual,
    required this.used,
    required this.unused,
  });

  bool get hasRecords => used.isNotEmpty;

  /// Reliefs claimed on top of the automatic RM9,000 individual relief
  /// (rebates such as zakat are NOT in here).
  double get reliefClaimed => result.reliefTotal - TaxRules.individualRelief;

  /// Reliefs that still have room under their cap, most room first.
  List<TaxReliefRow> roomLeft({int max = 3}) {
    final list = used.where((r) => (r.remaining ?? 0) > 0.5).toList()
      ..sort((a, b) => b.remaining!.compareTo(a.remaining!));
    return list.length <= max ? list : list.sublist(0, max);
  }

  static TaxSummary forYear(
    int year, {
    required List<TransactionItem> transactions,
  }) {
    final repo = TaxReliefRepository.instance;
    final settings = repo.settingsFor(year);

    final fromTx = transactions
        .where((t) => t.type == TxType.income && t.date.year == year)
        .fold(0.0, (s, t) => s + t.amount);
    final income = settings.incomeOverride ?? fromTx;

    final recorded = <String, double>{};
    for (final r in repo.recordsFor(year)) {
      recorded[r.reliefId] = (recorded[r.reliefId] ?? 0) + r.amount;
    }

    final result = TaxRules.calculate(
      income: income,
      claimedByRelief: recorded,
      taxPaid: settings.taxPaid,
      year: year,
    );

    final used = <TaxReliefRow>[];
    final unused = <TaxReliefType>[];
    for (final r in TaxRules.all) {
      if (!r.validIn(year)) continue;
      final raw = recorded[r.id] ?? 0;
      if (raw > 0) {
        used.add(TaxReliefRow(
          relief: r,
          recorded: raw,
          counted: result.claimed[r.id] ?? 0,
        ));
      } else {
        unused.add(r);
      }
    }
    used.sort((a, b) => b.counted.compareTo(a.counted));

    return TaxSummary(
      year: year,
      result: result,
      incomeIsManual: settings.incomeOverride != null,
      used: used,
      unused: unused,
    );
  }
}
