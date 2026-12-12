import 'package:flutter/material.dart';

import '../models/tax_relief.dart';
import '../models/transaction_item.dart';
import '../services/currency_data.dart';
import '../services/preferences_store.dart';
import '../services/tax_relief_repository.dart';
import '../services/tax_relief_rules.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'primary_button.dart';
import '../utils/money_input_formatter.dart';


Future<void> offerTaxRelief(
  BuildContext context,
  List<TransactionItem> added,
) async {
  if (PreferencesStore.role.value != 'Working Adult') return;

  final repo = TaxReliefRepository.instance;
  // A split transaction becomes ONE item with the total amount.
  final items = groupSplitLines(added);

  var asked = 0;
  for (final t in items) {
    if (asked >= 3) break;
    if (repo.isRecorded(t.id)) continue;
    final options = TaxRules.suggest(t);
    if (options.isEmpty) continue;
    if (!context.mounted) return;
    asked++;
    await showTaxReliefPrompt(context, item: t, options: options);
  }
}

/// The bottom sheet itself. Returns true when the user recorded it.
Future<bool?> showTaxReliefPrompt(
  BuildContext context, {
  required TransactionItem item,
  required List<TaxReliefType> options,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.resolveColor(AppColors.paper),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _TaxReliefPrompt(item: item, options: options),
  );
}

class _TaxReliefPrompt extends StatefulWidget {
  final TransactionItem item;
  final List<TaxReliefType> options;

  const _TaxReliefPrompt({required this.item, required this.options});

  @override
  State<_TaxReliefPrompt> createState() => _TaxReliefPromptState();
}

class _TaxReliefPromptState extends State<_TaxReliefPrompt> {
  late TaxReliefType _relief = widget.options.first;
  late final TextEditingController _amount;
  bool _edited = false; // true once the user types their own amount
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(text: _fmt(_suggestedAmount(_relief)));
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int get _year => widget.item.date.year;

  /// RM already recorded for this relief in this tax year.
  double _alreadyClaimed(TaxReliefType r) => TaxReliefRepository.instance
      .recordsFor(_year)
      .where((x) => x.reliefId == r.id)
      .fold(0.0, (s, x) => s + x.amount);

  /// RM still free under the yearly limit (null = no limit).
  double? _remaining(TaxReliefType r) {
    if (r.cap == null) return null;
    final left = r.cap! - _alreadyClaimed(r);
    return left < 0 ? 0 : left;
  }

  double _suggestedAmount(TaxReliefType r) {
    final left = _remaining(r);
    final spent = widget.item.amount;
    return (left == null || spent < left) ? spent : left;
  }

  String _fmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  void _pick(TaxReliefType r) {
    setState(() {
      _relief = r;
      if (!_edited) _amount.text = _fmt(_suggestedAmount(r));
    });
  }

  Future<void> _record() async {
    final value = double.tryParse(_amount.text.trim());
    if (value == null || value <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Enter an amount')));
      return;
    }
    setState(() => _saving = true);
    try {
      await TaxReliefRepository.instance.add(
        reliefId: _relief.id,
        title: widget.item.title,
        amount: value,
        date: widget.item.date,
        transactionId: widget.item.id,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Recorded in Tax Relief Planner')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not record: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTheme.resolveColor(AppColors.textMuted);
    final left = _remaining(_relief);
    final entered = double.tryParse(_amount.text.trim()) ?? 0;
    final overCap = left != null && entered > left;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 22, 22, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.resolveColor(AppColors.sageTint),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(_relief.emoji, style: const TextStyle(fontSize: 26)),
              ),
              const SizedBox(height: 14),
              Text(
                'Possible tax relief',
                style: AppTheme.heading(20),
              ),
              const SizedBox(height: 6),
              Text(
                '"${widget.item.title}" (${Money.format(widget.item.amount)}) '
                'may be eligible for ${_relief.name} for tax year $_year.',
                textAlign: TextAlign.center,
                style: AppTheme.body(13, color: AppColors.textMuted),
              ),
              if (widget.options.length > 1) ...[
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    for (final r in widget.options)
                      ChoiceChip(
                        label: Text('${r.emoji} ${r.name}'),
                        selected: r.id == _relief.id,
                        onSelected: (_) => _pick(r),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppTheme.resolveColor(AppColors.goldTint),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Text(
                  '${_relief.hint}\n\n'
                  '${_relief.isRebate ? 'Rebate' : 'Yearly limit'}: '
                  '${_relief.cap == null ? 'no fixed limit' : Money.format(_relief.cap!)}'
                  '${left == null ? '' : '  ·  Still available: ${Money.format(left)}'}',
                  style: AppTheme.body(12, color: AppColors.text),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                decoration: BoxDecoration(
                  color: AppTheme.resolveColor(AppColors.background),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                      color: AppTheme.resolveColor(AppColors.border)),
                ),
                child: Row(
                  children: [
                    Text('CLAIM AMOUNT',
                        style: AppTheme.body(10,
                            weight: FontWeight.w700,
                            color: AppColors.textFaint)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _amount,
                        textAlign: TextAlign.right,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        inputFormatters: [moneyFormatter],
                        onChanged: (_) => setState(() => _edited = true),
                        style: AppTheme.body(14, weight: FontWeight.w700),
                        decoration: InputDecoration(
                          border: InputBorder.none,
                          prefixText: '${Money.symbol} ',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (overCap)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    'Above the limit: only ${Money.format(left)} more will count '
                    'in the calculator.',
                    textAlign: TextAlign.center,
                    style: AppTheme.body(11,
                        color: AppTheme.resolveColor(AppColors.coral)),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'Only a suggestion. Check the conditions and keep your receipt.',
                textAlign: TextAlign.center,
                style: AppTheme.body(11, color: muted),
              ),
              const SizedBox(height: 16),
              PrimaryButton(
                label: 'Record in Tax Relief Planner',
                color: AppColors.sage,
                loading: _saving,
                onPressed: _record,
              ),
              TextButton(
                onPressed:
                    _saving ? null : () => Navigator.pop(context, false),
                child: Text('Not now',
                    style: AppTheme.body(13,
                        weight: FontWeight.w700, color: AppColors.textMuted)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
