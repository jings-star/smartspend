import 'package:flutter/material.dart';
import '../models/savings_goal.dart';
import '../models/transaction_item.dart';
import '../services/savings_goal_repository.dart';
import '../services/tax_relief_repository.dart';
import '../services/tax_relief_rules.dart';
import '../services/tax_summary.dart';
import '../services/transaction_repository.dart';
import '../services/weekly_summary_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'dashboard_ai_sheet.dart';
import '../widgets/dashboard_charts.dart';
import '../widgets/dashboard_data.dart';
import '../widgets/tax_relief_card.dart';
import 'dashboard_sheets.dart';
import 'export_report_sheet.dart';
import 'tax_planner_screen.dart';


class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key, this.transactions, this.goals});


  final List<TransactionItem>? transactions;
  final List<SavingsGoal>? goals;

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _txRepo = TransactionRepository.instance;
  final _goalRepo = SavingsGoalRepository.instance;
  final _taxRepo = TaxReliefRepository.instance;

  // Rebuild whenever transactions, goals or tax records change.
  late final Listenable _listenable =
      Listenable.merge([_txRepo, _goalRepo, _taxRepo]);

  DateTime? _selected;

  @override
  void initState() {
    super.initState();
    // Creates the "Weekly summary" notification when a new week has started.
    WeeklySummaryService.instance.start();
  }

  List<TransactionItem> get _all => widget.transactions ?? _txRepo.items;
  List<SavingsGoal> get _goals => widget.goals ?? _goalRepo.items;
  /// Every month from the first month with transactions up to the current
  /// month, including months in between that have no transactions.
  List<DateTime> get _months {
    final now = monthOf(DateTime.now());
    final withData = monthsIn(_all);
    final first = withData.isEmpty || withData.first.isAfter(now)
        ? now
        : withData.first;
    final months = <DateTime>[];
    var m = first;
    while (!m.isAfter(now)) {
      months.add(m);
      m = DateTime(m.year, m.month + 1);
    }
    // Keep any month with data that is later than the current month.
    for (final d in withData) {
      if (d.isAfter(now)) months.add(d);
    }
    return months;
  }

  /// The month being shown: the user's choice if it is still in the list,
  /// otherwise the latest month (the current month).
  DateTime get _month {
    final months = _months;
    if (months.isEmpty) return monthOf(DateTime.now());
    final s = _selected;
    if (s != null && months.any((m) => sameMonth(m, s))) return s;
    return months.last;
  }

  int get _index => _months.indexWhere((m) => sameMonth(m, _month));

  List<DateTime> get _chartMonths {
    final months = _months;
    return months.length <= 4 ? months : months.sublist(months.length - 4);
  }

  void _shift(int delta) {
    final months = _months;
    final i = _index + delta;
    if (i < 0 || i >= months.length) return;
    setState(() => _selected = months[i]);
  }

  Future<void> _chooseMonth() async {
    final m = await showMonthSheet(context, _months, _month);
    if (m != null) setState(() => _selected = m);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _listenable,
      builder: (context, _) {
        final stats = PeriodStats.month(_all, _month);
        final groups = pieGroups(stats);

        return Scaffold(
          backgroundColor: AppColors.background,
          body: SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              children: [
                _header(stats),
                const SizedBox(height: 14),
                _monthSelector(),
                const SizedBox(height: 14),

                if (!_all.any((t) => sameMonth(monthOf(t.date), _month)))
                  Padding(
                    padding: const EdgeInsets.only(top: 60),
                    child: Center(
                      child: Text(
                        'No transactions yet',
                        textAlign: TextAlign.center,
                        style: AppTheme.body(13, color: AppColors.textMuted),
                      ),
                    ),
                  )
                else ...[
                  _healthCard(stats),
                  const SizedBox(height: 12),

                  // Smart Recommendation — built from the real data
                  _recommendationCard(stats),
                  const SizedBox(height: 12),

                  _amountCard('INCOME', fmtMoney(stats.income), AppColors.sage),
                  const SizedBox(height: 10),

                  _amountCard(
                    'EXPENSES',
                    fmtMoney(stats.expense),
                    AppColors.terracottaDark,
                  ),
                  const SizedBox(height: 10),

                  _balanceCard(stats),
                  const SizedBox(height: 10),

                  _projectedCard(stats),
                  const SizedBox(height: 10),

                  _taxCard(),
                  const SizedBox(height: 22),

                  _sectionTitleWithTip(
                    'INCOME VS EXPENSES',
                    'Tap the chart for a bigger weekly/monthly view',
                  ),
                  const SizedBox(height: 8),
                  const ChartLegend(),
                  const SizedBox(height: 10),

                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => showIncomeExpenseSheet(
                      context,
                      all: _all,
                      months: _chartMonths,
                      selected: _month,
                    ),
                    child: IncomeExpenseChart(
                      labels: [for (final m in _chartMonths) monthShort(m)],
                      data: monthlyTotals(_all, _chartMonths),
                    ),
                  ),

                  const SizedBox(height: 22),
                  _sectionTitleWithTip(
                    'SPENDING SHARE BY CATEGORY',
                    'Tap the chart for a bigger weekly/monthly view',
                  ),
                  const SizedBox(height: 12),

                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => showCategoryPieSheet(
                      context,
                      all: _all,
                      month: _month,
                      stats: stats,
                    ),
                    child: Row(
                      children: [
                        PieChartView(groups: groups, size: 96),
                        const SizedBox(width: 24),
                        Expanded(
                          child: Column(
                            children: [
                              for (final g in groups) _legendRow(g, stats),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 22),
                  _sectionTitle('SPENDING BY CATEGORY'),
                  const SizedBox(height: 10),

                  for (final e in stats.categories)
                    _categoryRow(e, stats.categories.first.value),

                  _topExpensesSection(stats),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  // ---------- Tax relief ----------

  /// Tax is yearly, so the card shows the year of the month being viewed
  /// (never a future year, the planner only goes up to this year).
  Widget _taxCard() {
    final now = TaxRules.currentYear;
    final year = _month.year > now ? now : _month.year;
    final summary = TaxSummary.forYear(year, transactions: _all);
    return TaxReliefCard(
      summary: summary,
      onTap: () => Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => TaxPlannerScreen(initialYear: year)),
      ),
    );
  }

  // ---------- Header / month ----------

  Widget _header(PeriodStats stats) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Dashboard', style: AppTheme.heading(28)),
              const SizedBox(height: 4),
            ],
          ),
        ),
        _aiBtn(
          () => showDashboardAssistantSheet(
            context,
            stats: stats,
            month: _month,
            goals: _goals,
          ),
        ),
        const SizedBox(width: 10),
        _roundBtn(
          Icons.description,
          AppColors.text,
          Colors.white,
          () => showExportReportSheet(
            context,
            all: _all,
            months: _months,
            month: _month,
            goals: _goals,
          ),
        ),
      ],
    );
  }

  /// AI button, same look as the Budget screen's AI button.
  Widget _aiBtn(VoidCallback onTap) {
    final fill = AppTheme.resolveColor(AppColors.terracotta);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: fill,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: fill),
        ),
        child: const Icon(Icons.auto_awesome, size: 19, color: Colors.white),
      ),
    );
  }

  Widget _roundBtn(IconData icon, Color fg, Color bg, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: bg,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border),
        ),
        child: Icon(icon, size: 19, color: fg),
      ),
    );
  }

  Widget _monthSelector() {
    final months = _months;
    final canPrev = _index > 0;
    final canNext = _index >= 0 && _index < months.length - 1;

    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        _arrow(Icons.chevron_left, canPrev ? () => _shift(-1) : null),
        const SizedBox(width: 22),
        GestureDetector(
          onTap: months.isEmpty ? null : _chooseMonth,
          child: Row(
            children: [
              Text(
                monthYear(_month),
                style: AppTheme.body(15, weight: FontWeight.w800),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.expand_more,
                size: 18,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
        const SizedBox(width: 22),
        _arrow(Icons.chevron_right, canNext ? () => _shift(1) : null),
      ],
    );
  }

  Widget _arrow(IconData icon, VoidCallback? onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 32,
        height: 32,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          border: Border.all(color: AppColors.border),
        ),
        child: Icon(
          icon,
          size: 18,
          color: onTap == null ? AppColors.textFaint : AppColors.text,
        ),
      ),
    );
  }

  // ---------- Cards ----------

  Widget _healthCard(PeriodStats s) => GestureDetector(
    onTap: () => _showHealthBreakdown(s),
    child: _healthCardBody(s),
  );

  Widget _healthCardBody(PeriodStats s) {
    final prev = s.prevScore;
    final diff = prev == null ? null : s.healthScore - prev;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEADFD0),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE0D2BD)),
      ),
      child: Row(
        children: [
          HealthRing(score: s.healthScore, size: 54),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'FINANCIAL HEALTH',
                  style: AppTheme.body(
                    10,
                    weight: FontWeight.w800,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  s.healthLabel,
                  style: AppTheme.body(16, weight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  'Tap to see how it is calculated',
                  style: AppTheme.body(10, color: AppColors.textFaint),
                ),
                if (diff != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    diff >= 0
                        ? '↑ $diff points from last month'
                        : '↓ ${diff.abs()} points from last month',
                    style: AppTheme.body(
                      11,
                      weight: FontWeight.w700,
                      color: diff >= 0
                          ? AppColors.sage
                          : AppColors.terracottaDark,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Smart Recommendation ----------

  Widget _recommendationCard(PeriodStats s) {
    final rec = recommendationFor(s);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF5E9CC),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE8D6A8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.star, size: 13, color: AppColors.gold),
              const SizedBox(width: 6),
              Text(
                'SMART RECOMMENDATION',
                style: AppTheme.body(
                  10,
                  weight: FontWeight.w800,
                  color: AppColors.gold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '${rec.emoji}  ${rec.title}',
            style: AppTheme.body(14, weight: FontWeight.w800),
          ),
          const SizedBox(height: 6),
          Text(rec.body, style: AppTheme.body(12, color: AppColors.textMuted)),
        ],
      ),
    );
  }

  Widget _amountCard(String label, String amount, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTheme.body(
              10,
              weight: FontWeight.w800,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          Text(amount, style: AppTheme.heading(22, color: color)),
        ],
      ),
    );
  }

  Widget _balanceCard(PeriodStats s) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppColors.terracotta,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'REMAINING BALANCE',
            style: AppTheme.body(
              10,
              weight: FontWeight.w800,
              color: Colors.white.withOpacity(0.85),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            fmtMoney(s.balance),
            style: AppTheme.heading(26, color: Colors.white),
          ),
        ],
      ),
    );
  }

  Widget _projectedCard(PeriodStats s) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.paper,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'PROJECTED END-OF-MONTH BALANCE',
                  style: AppTheme.body(
                    10,
                    weight: FontWeight.w800,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  fmtMoney(s.projectedBalance.roundToDouble()),
                  style: AppTheme.heading(20),
                ),
              ],
            ),
          ),
          const Icon(Icons.show_chart, color: AppColors.textFaint),
        ],
      ),
    );
  }

  // ---------- Health score breakdown ----------

  void _showHealthBreakdown(PeriodStats s) {
    final b = s.healthBreakdown;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text('Financial health', style: AppTheme.heading(18)),
              const SizedBox(height: 4),
              Text(
                b.hasData
                    ? '${s.healthScore}/100 - ${s.healthLabel} '
                          '(${monthYear(s.start)})'
                    : 'Add income for ${monthYear(s.start)} to calculate your score.',
                style: AppTheme.body(12, color: AppColors.textMuted),
              ),
              const SizedBox(height: 16),
              for (final f in b.factors) _factorRow(f),
              const SizedBox(height: 4),
              Text(
                'The score adds up the three parts above (maximum 100).',
                style: AppTheme.body(11, color: AppColors.textFaint),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _factorRow(HealthFactor f) {
    final ratio = f.max <= 0 ? 0.0 : f.points / f.max;
    final color = ratio >= 0.7
        ? AppColors.sage
        : (ratio >= 0.4 ? AppColors.gold : AppColors.terracottaDark);
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  f.name,
                  style: AppTheme.body(13, weight: FontWeight.w800),
                ),
              ),
              Text(
                '${f.points}/${f.max}',
                style: AppTheme.body(12, weight: FontWeight.w800, color: color),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: ratio.clamp(0.0, 1.0).toDouble(),
              minHeight: 6,
              backgroundColor: AppColors.border,
              valueColor: AlwaysStoppedAnimation(color),
            ),
          ),
          const SizedBox(height: 4),
          Text(f.note, style: AppTheme.body(11, color: AppColors.textMuted)),
        ],
      ),
    );
  }

  // ---------- Top 5 expenses ----------

  Widget _topExpensesSection(PeriodStats s) {
    final list = topExpenses(_all, s.start, s.end);
    if (list.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 22),
        _sectionTitle('TOP 5 EXPENSES'),
        const SizedBox(height: 10),
        for (var i = 0; i < list.length; i++) _topExpenseRow(i + 1, list[i]),
      ],
    );
  }

  Widget _topExpenseRow(int rank, TransactionItem t) {
    final name = t.title.trim().isEmpty ? t.category : t.title;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
            ),
            child: Text(
              '$rank',
              style: AppTheme.body(11, weight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 10),
          Text(catEmoji(t.category), style: const TextStyle(fontSize: 18)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(12, weight: FontWeight.w800),
                ),
                Text(
                  '${t.category} · ${t.date.day} ${monthShort(t.date)}',
                  style: AppTheme.body(10, color: AppColors.textMuted),
                ),
              ],
            ),
          ),
          Text(
            fmtMoney(t.amount),
            style: AppTheme.body(
              12,
              weight: FontWeight.w800,
              color: AppColors.terracottaDark,
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Sections ----------

  Widget _sectionTitle(String s) => Text(
    s,
    style: AppTheme.body(
      11,
      weight: FontWeight.w800,
      color: AppColors.textMuted,
    ),
  );


  Widget _sectionTitleWithTip(String title, String tip) => Row(
    children: [
      _sectionTitle(title),
      const SizedBox(width: 2),
      Tooltip(
        message: tip,
        textStyle: AppTheme.body(
          11.5,
          color: AppTheme.resolveColor(AppColors.textMuted),
        ),
        // Open on tap (phones), not only on long-press / mouse hover.
        triggerMode: TooltipTriggerMode.tap,
        showDuration: const Duration(seconds: 6),
        preferBelow: true,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        margin: const EdgeInsets.symmetric(horizontal: 24),
        decoration: BoxDecoration(
          color: AppTheme.resolveColor(AppColors.paper),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x22000000),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: const Padding(
          padding: EdgeInsets.all(6),
          child: Icon(
            Icons.info_outline,
            size: 15,
            color: AppColors.textFaint,
          ),
        ),
      ),
    ],
  );

  Widget _hint(String s) => Padding(
    padding: const EdgeInsets.only(top: 4),
    child: Center(
      child: Text(s, style: AppTheme.body(10, color: AppColors.textFaint)),
    ),
  );

  Widget _legendRow(PieGroup g, PeriodStats s) {
    final pct = s.totalExpenseForPct <= 0
        ? 0
        : (g.amount / s.totalExpenseForPct * 100).round();

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: g.color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 8),
          Text(catEmoji(g.label), style: const TextStyle(fontSize: 11)),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              g.label,
              style: AppTheme.body(11, weight: FontWeight.w600),
            ),
          ),
          Text('$pct%', style: AppTheme.body(11, weight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _categoryRow(MapEntry<String, double> e, double max) {
    final color = catColor(e.key);

    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => showCategoryDetailSheet(
        context,
        all: _all,
        month: _month,
        category: e.key,
        total: e.value,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: color.withOpacity(0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                catEmoji(e.key),
                style: const TextStyle(fontSize: 16),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          e.key,
                          style: AppTheme.body(12, weight: FontWeight.w800),
                        ),
                      ),
                      Text(
                        fmtMoney(e.value),
                        style: AppTheme.body(
                          11,
                          weight: FontWeight.w700,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: max <= 0 ? 0 : e.value / max,
                      minHeight: 6,
                      backgroundColor: AppColors.border,
                      valueColor: AlwaysStoppedAnimation(color),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_right,
              size: 18,
              color: AppColors.textFaint,
            ),
          ],
        ),
      ),
    );
  }
}