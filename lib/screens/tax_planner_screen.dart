import 'package:flutter/material.dart';

import '../models/tax_relief.dart';
import '../models/transaction_item.dart';
import '../services/currency_data.dart';
import '../services/tax_relief_repository.dart';
import '../services/tax_relief_rules.dart';
import '../services/transaction_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/primary_button.dart';
import '../widgets/round_back_button.dart';
import '../utils/money_input_formatter.dart';

class TaxPlannerScreen extends StatefulWidget {
  const TaxPlannerScreen({super.key, this.initialYear});

  final int? initialYear;

  @override
  State<TaxPlannerScreen> createState() => _TaxPlannerScreenState();
}

class _TaxPlannerScreenState extends State<TaxPlannerScreen> {
  final _repo = TaxReliefRepository.instance;
  final _tx = TransactionRepository.instance;
  late int _year = _startYear();

  int _startYear() {
    final now = TaxRules.currentYear;
    final y = widget.initialYear ?? now;
    return y.clamp(now - 5, now).toInt();
  }

  Color _c(Color c) => AppTheme.resolveColor(c);

  double _incomeFromTransactions(int year) => _tx.items
      .where((t) => t.type == TxType.income && t.date.year == year)
      .fold(0.0, (s, t) => s + t.amount);

  TaxResult _calculate() {
    final settings = _repo.settingsFor(_year);
    final income =
        settings.incomeOverride ?? _incomeFromTransactions(_year);
    final byRelief = <String, double>{};
    for (final r in _repo.recordsFor(_year)) {
      byRelief[r.reliefId] = (byRelief[r.reliefId] ?? 0) + r.amount;
    }
    return TaxRules.calculate(
      income: income,
      claimedByRelief: byRelief,
      taxPaid: settings.taxPaid,
      year: _year,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _c(AppColors.background),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _c(AppColors.terracotta),
        foregroundColor: Colors.white,
        onPressed: _addManual,
        icon: const Icon(Icons.add),
        label: Text('Add expense',
            style: AppTheme.body(13,
                weight: FontWeight.w700, color: Colors.white)),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([_repo, _tx]),
          builder: (context, _) {
            final result = _calculate();
            final settings = _repo.settingsFor(_year);
            final records = _repo.recordsFor(_year);
            final fromTx = _incomeFromTransactions(_year);

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
              children: [
                Row(
                  children: [
                    const RoundBackButton(),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text('Tax Relief Planner',
                          style: AppTheme.heading(20)),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                _yearPicker(),
                const SizedBox(height: 14),
                _calculatorCard(result, settings, fromTx),
                const SizedBox(height: 18),
                Text('Reliefs this year', style: AppTheme.heading(16)),
                const SizedBox(height: 10),
                _reliefList(result),
                const SizedBox(height: 16),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _yearPicker() {
    final now = TaxRules.currentYear;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          onPressed: _year > now - 5 ? () => setState(() => _year--) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Column(
          children: [
            Text('Year of assessment $_year',
                style: AppTheme.body(14, weight: FontWeight.w800)),
            Text(
              'Income earned Jan to Dec $_year'
              '${_year == now ? '  ·  file in ${_year + 1}' : ''}',
              style: AppTheme.body(11, color: AppColors.textMuted),
            ),
          ],
        ),
        IconButton(
          onPressed: _year < now ? () => setState(() => _year++) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }

  Widget _calculatorCard(
      TaxResult r, TaxYearSettings settings, double fromTx) {
    final owe = r.balance > 0;
    final refund = r.balance < 0;
    final headline = owe
        ? 'Tax still to pay'
        : refund
            ? 'Expected refund'
            : 'Tax payable';
    final headlineColor =
        owe ? AppColors.terracottaDark : AppColors.sage;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: _c(AppColors.paper),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: _c(AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  headline,
                  style: AppTheme.body(12,
                      weight: FontWeight.w700, color: AppColors.textMuted),
                ),
              ),
              GestureDetector(
                onTap: () => _editSettings(settings, fromTx),
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    Icons.edit_outlined,
                    size: 18,
                    color: _c(AppColors.terracottaDark),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            Money.format(r.balance.abs()),
            style: AppTheme.heading(30, color: headlineColor),
          ),
          if (r.taxSaved > 0.5) ...[
            const SizedBox(height: 4),
            Text(
              'Your recorded reliefs save you about ${Money.format(r.taxSaved)} in tax.',
              style: AppTheme.body(12, color: AppColors.sage),
            ),
          ],
          const SizedBox(height: 14),
          _line('Annual income', r.income,
              note: settings.incomeOverride == null
                  ? 'from your income transactions'
                  : null),
          _line('Total reliefs (incl. RM9,000 individual)', -r.reliefTotal),
          const Divider(height: 22),
          _line('Chargeable income', r.chargeableIncome, bold: true),
          _line('Tax on chargeable income', r.grossTax),
          if (r.rebates > 0) _line('Rebates', -r.rebates),
          const Divider(height: 22),
          _line('Total tax payable', r.taxPayable, bold: true),
          _line('Already paid (PCB / MTD)', -r.taxPaid),
        ],
      ),
    );
  }

  Widget _line(String label, double value,
      {bool bold = false, String? note}) {
    final negative = value < 0;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: AppTheme.body(13,
                        weight: bold ? FontWeight.w800 : FontWeight.w600)),
                if (note != null)
                  Text(note,
                      style: AppTheme.body(10, color: AppColors.textFaint)),
              ],
            ),
          ),
          Text(
            '${negative ? '- ' : ''}${Money.format(value.abs())}',
            style: AppTheme.body(13,
                weight: bold ? FontWeight.w800 : FontWeight.w700),
          ),
        ],
      ),
    );
  }

  Future<void> _editSettings(TaxYearSettings s, double fromTx) async {
    final result = await showModalBottomSheet<TaxYearSettings>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _c(AppColors.paper),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _SettingsSheet(settings: s, fromTransactions: fromTx),
    );
    if (result != null) await _repo.saveSettings(_year, result);
  }

  // ----------------------------------------------------------------
  // RELIEF LIST + RECORDS
  // ----------------------------------------------------------------

  Widget _reliefList(TaxResult result) {
    final shown = TaxRules.all.where((r) => r.validIn(_year)).toList()
      // Reliefs the user already used come first.
      ..sort((a, b) =>
          (result.claimed[b.id] ?? 0).compareTo(result.claimed[a.id] ?? 0));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: _c(AppColors.paper),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _c(AppColors.border)),
      ),
      child: Column(
        children: [
          for (int i = 0; i < shown.length; i++) ...[
            _reliefRow(shown[i], result.claimed[shown[i].id] ?? 0),
            if (i < shown.length - 1)
              Divider(height: 1, color: _c(AppColors.border)),
          ],
        ],
      ),
    );
  }

  Widget _reliefRow(TaxReliefType r, double claimed) {
    final cap = r.cap;
    final progress = cap == null ? (claimed > 0 ? 1.0 : 0.0) : (claimed / cap);
    return InkWell(
      onTap: () => _showHint(r),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Text(r.emoji, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.name,
                      style: AppTheme.body(13, weight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: progress.clamp(0.0, 1.0),
                      minHeight: 6,
                      backgroundColor: _c(AppColors.border),
                      color: _c(AppColors.sage),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Text(
              cap == null
                  ? Money.format(claimed)
                  : '${Money.format(claimed)} / ${Money.format(cap)}',
              style: AppTheme.body(11,
                  weight: FontWeight.w700, color: AppColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  /// Tap a relief type: shows its rules and the expenses recorded under it.
  void _showHint(TaxReliefType r) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _c(AppColors.paper),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => ListenableBuilder(
        listenable: _repo,
        builder: (context, _) {
          final records = _repo
              .recordsFor(_year)
              .where((x) => x.reliefId == r.id)
              .toList();
          final total = records.fold(0.0, (s, x) => s + x.amount);
          final counted =
              r.cap == null ? total : (total < r.cap! ? total : r.cap!);

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.75,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 22, 22, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('${r.emoji} ${r.name}',
                        style: AppTheme.heading(18)),
                    const SizedBox(height: 6),
                    Text(
                      r.cap == null
                          ? 'Counted: ${Money.format(counted)}  ·  No fixed limit'
                          : 'Counted: ${Money.format(counted)} / ${Money.format(r.cap!)}',
                      style: AppTheme.body(13, weight: FontWeight.w700),
                    ),
                    if (r.cap != null && total > r.cap!)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          'You recorded ${Money.format(total)}, but only the '
                          'limit counts.',
                          style: AppTheme.body(11,
                              color: AppTheme.resolveColor(AppColors.coral)),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Text(r.hint,
                        style: AppTheme.body(12, color: AppColors.textMuted)),
                    const SizedBox(height: 14),
                    Divider(height: 1, color: _c(AppColors.border)),
                    const SizedBox(height: 12),
                    Text('Recorded expenses', style: AppTheme.heading(15)),
                    const SizedBox(height: 8),
                    if (records.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          'Nothing recorded under this relief for $_year yet.',
                          style:
                              AppTheme.body(12, color: AppColors.textMuted),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final x in records)
                              Padding(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(x.title,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: AppTheme.body(13,
                                                  weight: FontWeight.w700)),
                                          Text(
                                            '${x.date.day}/${x.date.month}/${x.date.year}',
                                            style: AppTheme.body(11,
                                                color: AppColors.textMuted),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(Money.format(x.amount),
                                        style: AppTheme.body(13,
                                            weight: FontWeight.w800)),
                                    IconButton(
                                      visualDensity: VisualDensity.compact,
                                      onPressed: () => _repo.delete(x.id),
                                      icon: Icon(Icons.close,
                                          size: 16,
                                          color: _c(AppColors.textFaint)),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _emptyRecords() => Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: _c(AppColors.paper),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: _c(AppColors.border)),
        ),
        child: Text(
          'Nothing recorded for $_year yet. When you save an expense that may '
          'qualify (laptop, gym, tuition, insurance...), SmartSpend will ask '
          'if you want to record it here.',
          style: AppTheme.body(12, color: AppColors.textMuted),
        ),
      );

  Widget _recordTile(TaxRecord r) {
    final type = TaxRules.byId(r.reliefId);
    return Dismissible(
      key: ValueKey(r.id),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 20),
        child: Icon(Icons.delete_outline, color: _c(AppColors.coral)),
      ),
      onDismissed: (_) => _repo.delete(r.id),
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: _c(AppColors.paper),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _c(AppColors.border)),
        ),
        child: Row(
          children: [
            Text(type?.emoji ?? '🧾', style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: AppTheme.body(13, weight: FontWeight.w700)),
                  Text(
                    '${type?.name ?? r.reliefId}  ·  '
                    '${r.date.day}/${r.date.month}/${r.date.year}',
                    style: AppTheme.body(11, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            Text(Money.format(r.amount),
                style: AppTheme.body(13, weight: FontWeight.w800)),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: () => _repo.delete(r.id),
              icon: Icon(Icons.close, size: 16, color: _c(AppColors.textFaint)),
            ),
          ],
        ),
      ),
    );
  }

  // ----------------------------------------------------------------
  // MANUAL ENTRY (for things not paid through the app)
  // ----------------------------------------------------------------

  Future<void> _addManual() async {
    final result = await showModalBottomSheet<_ManualEntry>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _c(AppColors.paper),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => _ManualAddSheet(year: _year),
    );
    if (result == null) return;

    final now = DateTime.now();
    // Put it in the year being viewed (today's date if it is the current year).
    final date = _year == now.year ? now : DateTime(_year, 12, 31);
    await _repo.add(
      reliefId: result.relief.id,
      title: result.title.isEmpty ? result.relief.name : result.title,
      amount: result.amount,
      date: date,
    );
  }
}

class _ManualEntry {
  final TaxReliefType relief;
  final String title;
  final double amount;
  const _ManualEntry(this.relief, this.title, this.amount);
}

/// Bottom sheet with the same field style as the Add transaction form.
class _ManualAddSheet extends StatefulWidget {
  final int year;
  const _ManualAddSheet({required this.year});

  @override
  State<_ManualAddSheet> createState() => _ManualAddSheetState();
}

class _ManualAddSheetState extends State<_ManualAddSheet> {
  late final List<TaxReliefType> _options =
      TaxRules.all.where((r) => r.validIn(widget.year)).toList();
  TaxReliefType? _relief;
  final _title = TextEditingController();
  final _amount = TextEditingController();

  Color _c(Color c) => AppTheme.resolveColor(c);

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _pickRelief() async {
    final picked = await showModalBottomSheet<TaxReliefType>(
      context: context,
      isScrollControlled: true,
      backgroundColor: _c(AppColors.paper),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Relief type', style: AppTheme.heading(18)),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final r in _options)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading:
                            Text(r.emoji, style: const TextStyle(fontSize: 20)),
                        title: Text(r.name,
                            style: AppTheme.body(14, weight: FontWeight.w600)),
                        subtitle: Text(
                          r.cap == null
                              ? 'No fixed limit'
                              : 'Limit ${Money.format(r.cap!)}',
                          style: AppTheme.body(11, color: AppColors.textMuted),
                        ),
                        onTap: () => Navigator.pop(context, r),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) setState(() => _relief = picked);
  }

  void _submit() {
    final value = double.tryParse(_amount.text.trim());
    if (_relief == null) {
      _snack('Select a relief type');
      return;
    }
    if (value == null || value <= 0) {
      _snack('Enter an amount');
      return;
    }
    Navigator.pop(context, _ManualEntry(_relief!, _title.text.trim(), value));
  }

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  Widget _box({
    required String label,
    required Widget child,
    VoidCallback? onTap,
    bool stacked = false,
  }) {
    final labelText = Text(
      label,
      style: AppTheme.body(10,
          weight: FontWeight.w700, color: AppColors.textFaint),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: _c(AppColors.background),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _c(AppColors.border)),
          ),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [labelText, child],
                )
              : Row(
                  children: [
                    labelText,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: child,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _relief;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Add to Tax Relief Planner', style: AppTheme.heading(18)),
              const SizedBox(height: 4),
              Text('Tax year ${widget.year}',
                  style: AppTheme.body(12, color: AppColors.textMuted)),
              const SizedBox(height: 16),
              _box(
                label: 'RELIEF',
                onTap: _pickRelief,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        r == null ? 'Select relief' : '${r.emoji} ${r.name}',
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(14,
                            weight: FontWeight.w600,
                            color: r == null
                                ? AppColors.textFaint
                                : AppColors.text),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(Icons.keyboard_arrow_down,
                        size: 18, color: _c(AppColors.textFaint)),
                  ],
                ),
              ),
              _box(
                label: 'AMOUNT',
                child: TextField(
                  controller: _amount,
                  textAlign: TextAlign.right,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [moneyFormatter],
                  style: AppTheme.body(14, weight: FontWeight.w700),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    prefixText: '${Money.symbol} ',
                    prefixStyle: AppTheme.body(14,
                        weight: FontWeight.w700, color: AppColors.textMuted),
                    hintText: '0',
                    hintStyle: AppTheme.body(14,
                        weight: FontWeight.w700, color: AppColors.textFaint),
                  ),
                ),
              ),
              _box(
                label: 'NOTES',
                stacked: true,
                child: TextField(
                  controller: _title,
                  minLines: 1,
                  maxLines: 2,
                  style: AppTheme.body(14, weight: FontWeight.w600),
                  decoration: InputDecoration(
                    isDense: true,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.only(top: 6),
                    hintText: 'What was it?',
                    hintStyle: AppTheme.body(14,
                        weight: FontWeight.w600, color: AppColors.textFaint),
                  ),
                ),
              ),
              if (r != null)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: _c(AppColors.goldTint),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    '${r.hint}\n\n'
                    '${r.isRebate ? 'Rebate' : 'Yearly limit'}: '
                    '${r.cap == null ? 'no fixed limit' : Money.format(r.cap!)}',
                    style: AppTheme.body(12, color: AppColors.text),
                  ),
                ),
              const SizedBox(height: 6),
              PrimaryButton(
                label: 'Add to planner',
                color: AppColors.sage,
                onPressed: _submit,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Bottom sheet for annual income and tax already paid (same field style
/// as the Add transaction form).
class _SettingsSheet extends StatefulWidget {
  final TaxYearSettings settings;
  final double fromTransactions;
  const _SettingsSheet({required this.settings, required this.fromTransactions});

  @override
  State<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends State<_SettingsSheet> {
  late final TextEditingController _income = TextEditingController(
    text: widget.settings.incomeOverride == null
        ? ''
        : widget.settings.incomeOverride!.toStringAsFixed(2),
  );
  late final TextEditingController _paid = TextEditingController(
    text: widget.settings.taxPaid == 0
        ? ''
        : widget.settings.taxPaid.toStringAsFixed(2),
  );

  Color _c(Color c) => AppTheme.resolveColor(c);

  @override
  void dispose() {
    _income.dispose();
    _paid.dispose();
    super.dispose();
  }

  void _save() {
    final income = double.tryParse(_income.text.trim());
    Navigator.pop(
      context,
      TaxYearSettings(
        // Empty (or 0) = use the income transactions.
        incomeOverride: (income != null && income > 0) ? income : null,
        taxPaid: double.tryParse(_paid.text.trim()) ?? 0,
      ),
    );
  }

  Widget _field(String label, TextEditingController ctrl, String hint) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _c(AppColors.background),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _c(AppColors.border)),
      ),
      child: Row(
        children: [
          Text(label,
              style: AppTheme.body(10,
                  weight: FontWeight.w700, color: AppColors.textFaint)),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: ctrl,
              textAlign: TextAlign.right,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [moneyFormatter],
              style: AppTheme.body(14, weight: FontWeight.w700),
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                prefixText: '${Money.symbol} ',
                prefixStyle: AppTheme.body(14,
                    weight: FontWeight.w700, color: AppColors.textMuted),
                hintText: hint,
                hintStyle: AppTheme.body(14,
                    weight: FontWeight.w700, color: AppColors.textFaint),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _help(String text) => Padding(
        padding: const EdgeInsets.fromLTRB(6, 0, 6, 14),
        child: Text(text,
            style: AppTheme.body(11, color: AppColors.textMuted)),
      );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Income & tax paid', style: AppTheme.heading(18)),
              const SizedBox(height: 16),
              _field('ANNUAL INCOME', _income, '0'),
              _help('Leave empty to use your income transactions '
                  '(${Money.format(widget.fromTransactions)}).'),
              _field('TAX PAID', _paid, '0'),
              _help('Tax already deducted from your salary (PCB / MTD). '
                  'See your payslips or EA form.'),
              const SizedBox(height: 4),
              PrimaryButton(
                label: 'Save',
                color: AppColors.sage,
                onPressed: _save,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
