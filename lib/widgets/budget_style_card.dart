import 'package:flutter/material.dart';

import '../models/budget.dart';
import '../models/recurring_transaction.dart' show currencySymbol, formatMoney;
import '../services/budget_store.dart';
import '../services/budget_style_service.dart';
import '../services/preferences_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/money_input_formatter.dart';

/// The card under the "Total budgeted" card on the Budget page.
/// It changes with the budgeting style chosen in Preferences:
///
///   50 / 30 / 20   Needs, Wants and Savings bars
///   Zero-Based     "Left to assign" (income - budgets)
///   Pay First      savings amount first, then what is spendable
///   Envelope       how many envelopes are empty / running low
class BudgetStyleCard extends StatelessWidget {
  final List<Budget> budgets;
  const BudgetStyleCard({super.key, required this.budgets});

  @override
  Widget build(BuildContext context) {
    final style = BudgetStyleService.current;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      decoration: BoxDecoration(
        color: AppTheme.resolveColor(AppColors.paper),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.resolveColor(AppColors.terracottaTint),
                  shape: BoxShape.circle,
                ),
                child: Text(style.emoji, style: const TextStyle(fontSize: 17)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(style.title,
                        style: AppTheme.body(13, weight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(
                      style.tagline,
                      style: AppTheme.body(
                        10.5,
                        color: AppTheme.resolveColor(AppColors.textMuted),
                      ),
                    ),
                  ],
                ),
              ),
              if (style != BudgetStyle.envelope)
                _LinkButton(
                  label: 'Income',
                  onTap: () => _askIncome(context),
                ),
            ],
          ),
          const SizedBox(height: 14),
          switch (style) {
            BudgetStyle.rule503020 => _rule(context),
            BudgetStyle.zeroBased => _zero(context),
            BudgetStyle.payYourselfFirst => _payFirst(context),
            BudgetStyle.envelope => _envelope(),
          },
        ],
      ),
    );
  }

  // ----------------------------------------------------------------
  // 50 / 30 / 20
  // ----------------------------------------------------------------

  Widget _rule(BuildContext context) {
    final r = BudgetStyleService.rule503020();
    if (r == null) return _needIncome(context);
    final symbol = currencySymbol();

    final savingsOk = r.left >= r.savingsTarget;
    return Column(
      children: [
        _MeterRow(
          label: 'Needs · 50%',
          value: '$symbol ${formatMoney(r.needsSpent)} / '
              '${formatMoney(r.needsCap)}',
          ratio: r.needsCap <= 0 ? 0 : r.needsSpent / r.needsCap,
        ),
        const SizedBox(height: 12),
        _MeterRow(
          label: 'Wants · 30%',
          value: '$symbol ${formatMoney(r.wantsSpent)} / '
              '${formatMoney(r.wantsCap)}',
          ratio: r.wantsCap <= 0 ? 0 : r.wantsSpent / r.wantsCap,
        ),
        const SizedBox(height: 12),
        _MeterRow(
          label: 'Savings · 20%',
          value: '$symbol ${formatMoney(r.left < 0 ? 0 : r.left)} left / '
              'target ${formatMoney(r.savingsTarget)}',
          ratio: r.savingsTarget <= 0
              ? 1
              : (r.left < 0 ? 0 : r.left) / r.savingsTarget,
          higherIsBetter: true,
        ),
        const SizedBox(height: 10),
        _Note(
          savingsOk
              ? 'On track: your 20% savings are still protected.'
              : 'Careful: spending is eating into your 20% savings.',
          color: savingsOk
              ? AppTheme.resolveColor(AppColors.sage)
              : AppTheme.resolveColor(AppColors.coral),
        ),
      ],
    );
  }

  // ----------------------------------------------------------------
  // ZERO-BASED
  // ----------------------------------------------------------------

  Widget _zero(BuildContext context) {
    final income = BudgetStyleService.monthlyIncome();
    if (income == null) return _needIncome(context);
    final symbol = currencySymbol();

    final assigned = BudgetStyleService.assignedMonthly();
    final left = income - assigned;
    final done = left.abs() < 0.005;
    final over = left < -0.005;

    final color = done
        ? AppTheme.resolveColor(AppColors.sage)
        : over
            ? AppTheme.resolveColor(AppColors.coral)
            : AppTheme.resolveColor(AppColors.gold);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          done
              ? 'FULLY ASSIGNED'
              : over
                  ? 'OVER-ASSIGNED BY'
                  : 'LEFT TO ASSIGN',
          style: AppTheme.body(10,
              weight: FontWeight.w700,
              color: AppTheme.resolveColor(AppColors.textMuted)),
        ),
        const SizedBox(height: 4),
        Text(
          done
              ? '$symbol 0.00  ✓'
              : '$symbol ${formatMoney(left.abs())}',
          style: AppTheme.heading(26, color: color),
        ),
        const SizedBox(height: 8),
        _Bar(
          value: income <= 0 ? 0 : (assigned / income).clamp(0.0, 1.0),
          color: color,
        ),
        const SizedBox(height: 8),
        Text(
          'Income $symbol ${formatMoney(income)} · '
          'Assigned $symbol ${formatMoney(assigned)}',
          style: AppTheme.body(11,
              color: AppTheme.resolveColor(AppColors.textMuted)),
        ),
        const SizedBox(height: 8),
        _Note(
          done
              ? 'Every bit of income has a job.'
              : over
                  ? 'Your budgets are more than your income. Lower one of them.'
                  : 'Assign the rest to a category. Tip: add a Savings '
                      'category so saving also gets a job.',
          color: color,
        ),
      ],
    );
  }

  // ----------------------------------------------------------------
  // PAY YOURSELF FIRST
  // ----------------------------------------------------------------

  Widget _payFirst(BuildContext context) {
    final income = BudgetStyleService.monthlyIncome();
    final target = BudgetStyleService.savingsTarget();
    if (income == null || target == null) return _needIncome(context);
    final symbol = currencySymbol();

    final spendable = income - target;
    final spent = BudgetStyleService.expensesThisMonth();
    final left = spendable - spent;
    final planned = BudgetStyleService.assignedMonthly();
    final saved = BudgetStyleService.savedThisMonth;

    final ratio = spendable <= 0 ? 1.0 : spent / spendable;
    final color = ratio > 1
        ? AppTheme.resolveColor(AppColors.coral)
        : ratio >= 0.9
            ? AppTheme.resolveColor(AppColors.gold)
            : AppTheme.resolveColor(AppColors.sage);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('SAVE FIRST',
                      style: AppTheme.body(10,
                          weight: FontWeight.w700,
                          color: AppTheme.resolveColor(AppColors.textMuted))),
                  const SizedBox(height: 3),
                  Text(
                    '$symbol ${formatMoney(target)}  '
                    '(${BudgetStyleService.savingsPercent}%)',
                    style: AppTheme.heading(20,
                        color: AppTheme.resolveColor(AppColors.sage)),
                  ),
                ],
              ),
            ),
            _LinkButton(label: 'Change %', onTap: () => _pickPercent(context)),
          ],
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            Expanded(
              child: Text(
                saved
                    ? 'Set aside for this month ✓'
                    : 'Move this to savings as soon as income arrives.',
                style: AppTheme.body(11.5,
                    color: AppTheme.resolveColor(AppColors.textMuted)),
              ),
            ),
            Switch(
              value: saved,
              activeThumbColor: AppTheme.resolveColor(AppColors.sage),
              onChanged: (v) =>
                  PreferencesStore.setMonthSaved(BudgetStyleService.monthKey(), v),
            ),
          ],
        ),
        Divider(height: 18, color: AppTheme.resolveColor(AppColors.border)),
        _MeterRow(
          label: 'Spendable $symbol ${formatMoney(spendable)}',
          value: left >= 0
              ? '$symbol ${formatMoney(left)} left'
              : '$symbol ${formatMoney(-left)} over',
          ratio: ratio,
        ),
        if (planned > spendable + 0.005) ...[
          const SizedBox(height: 10),
          _Note(
            'Your budgets ($symbol ${formatMoney(planned)}) are more than '
            'what is spendable after saving.',
            color: AppTheme.resolveColor(AppColors.coral),
          ),
        ],
      ],
    );
  }

  // ----------------------------------------------------------------
  // ENVELOPE
  // ----------------------------------------------------------------

  Widget _envelope() {
    final symbol = currencySymbol();
    if (budgets.isEmpty) {
      return Text(
        'Tap + to create your first envelope: a fixed amount for a category.',
        style: AppTheme.body(11.5,
            color: AppTheme.resolveColor(AppColors.textMuted)),
      );
    }

    var empty = 0, low = 0;
    var left = 0.0;
    for (final b in budgets) {
      if (b.progress >= 1) {
        empty++;
      } else if (b.status == BudgetStatus.warning) {
        low++;
      }
      final room = (b.amount - b.spent) * b.period.monthlyFactor;
      if (room > 0) left += room;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('LEFT IN ALL ENVELOPES',
            style: AppTheme.body(10,
                weight: FontWeight.w700,
                color: AppTheme.resolveColor(AppColors.textMuted))),
        const SizedBox(height: 4),
        Text('$symbol ${formatMoney(left)}',
            style: AppTheme.heading(26,
                color: AppTheme.resolveColor(AppColors.text))),
        const SizedBox(height: 8),
        Row(
          children: [
            _Pill('${budgets.length} envelopes',
                AppTheme.resolveColor(AppColors.textMuted)),
            const SizedBox(width: 8),
            _Pill('$empty empty', AppTheme.resolveColor(AppColors.coral)),
            const SizedBox(width: 8),
            _Pill('$low running low', AppTheme.resolveColor(AppColors.gold)),
          ],
        ),
        const SizedBox(height: 10),
        _Note(
          'When an envelope is empty, stop spending on it or move money '
          'from another envelope. Use "Split by week" for weekly envelopes.',
          color: AppTheme.resolveColor(AppColors.textMuted),
        ),
      ],
    );
  }

  // ----------------------------------------------------------------
  // Shared
  // ----------------------------------------------------------------

  Widget _needIncome(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            'Add your monthly income to use this style.',
            style: AppTheme.body(12,
                color: AppTheme.resolveColor(AppColors.textMuted)),
          ),
        ),
        const SizedBox(width: 10),
        _LinkButton(label: 'Set income', onTap: () => _askIncome(context)),
      ],
    );
  }

  Future<void> _askIncome(BuildContext context) async {
    final symbol = currencySymbol();
    final planned = BudgetStyleService.plannedIncome();
    final controller = TextEditingController(
        text: planned == null ? '' : planned.toStringAsFixed(2));

    final value = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.resolveColor(AppColors.paper),
        title: Text('Monthly income', style: AppTheme.heading(17)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: controller,
              autofocus: true,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [moneyFormatter],
              decoration: InputDecoration(
                prefixText: '$symbol ',
                hintText: '0.00',
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'If you log more income this month, the higher amount is used.',
              style: AppTheme.body(11,
                  color: AppTheme.resolveColor(AppColors.textMuted)),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final v = double.tryParse(
                  controller.text.trim().replaceAll(',', ''));
              if (v != null && v > 0) Navigator.pop(ctx, v);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (value != null) await BudgetStyleService.saveMonthlyIncome(value);
  }

  Future<void> _pickPercent(BuildContext context) async {
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        backgroundColor: AppTheme.resolveColor(AppColors.paper),
        title: Text('Save first', style: AppTheme.heading(17)),
        children: [
          for (final p in const [10, 15, 20, 25, 30])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(ctx, p),
              child: Text(
                '$p% of income',
                style: AppTheme.body(
                  13.5,
                  weight: p == BudgetStyleService.savingsPercent
                      ? FontWeight.w800
                      : FontWeight.w500,
                ),
              ),
            ),
        ],
      ),
    );
    if (picked == null) return;
    PreferencesStore.savingsPercent.value = picked;
    await PreferencesStore.save();
  }
}

// ------------------------------------------------------------------
// Small pieces
// ------------------------------------------------------------------

Color _meterColor(double ratio, bool higherIsBetter) {
  if (higherIsBetter) {
    return ratio >= 1
        ? AppTheme.resolveColor(AppColors.sage)
        : AppTheme.resolveColor(AppColors.coral);
  }
  final warnAt = (BudgetStore.instance.commonAlertThreshold ??
          defaultBudgetAlertThreshold) /
      100;
  if (ratio > 1) return AppTheme.resolveColor(AppColors.coral);
  if (ratio >= warnAt) return AppTheme.resolveColor(AppColors.gold);
  return AppTheme.resolveColor(AppColors.sage);
}

class _MeterRow extends StatelessWidget {
  final String label;
  final String value;
  final double ratio;
  final bool higherIsBetter;
  const _MeterRow({
    required this.label,
    required this.value,
    required this.ratio,
    this.higherIsBetter = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = _meterColor(ratio, higherIsBetter);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label, style: AppTheme.body(11.5, weight: FontWeight.w700)),
            Text(
              value,
              style: AppTheme.body(11, weight: FontWeight.w700, color: color),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _Bar(value: ratio.clamp(0.0, 1.0), color: color),
      ],
    );
  }
}

class _Bar extends StatelessWidget {
  final double value;
  final Color color;
  const _Bar({required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: LinearProgressIndicator(
        value: value,
        minHeight: 6,
        backgroundColor: AppTheme.resolveColor(AppColors.backgroundDeep),
        valueColor: AlwaysStoppedAnimation(color),
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final String text;
  final Color color;
  const _Note(this.text, {required this.color});

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: AppTheme.body(11, weight: FontWeight.w600, color: color),
    );
  }
}

class _Pill extends StatelessWidget {
  final String text;
  final Color color;
  const _Pill(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        text,
        style: AppTheme.body(10.5, weight: FontWeight.w700, color: color),
      ),
    );
  }
}

class _LinkButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _LinkButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Text(
          label,
          style: AppTheme.body(
            12,
            weight: FontWeight.w800,
            color: AppTheme.resolveColor(AppColors.terracottaDark),
          ),
        ),
      ),
    );
  }
}
