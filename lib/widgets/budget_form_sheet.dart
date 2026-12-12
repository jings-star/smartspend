import 'package:flutter/material.dart';

import '../models/budget.dart';
import '../models/recurring_transaction.dart'
    show currencySymbol, formatMoney;
import '../services/budget_store.dart';
import '../services/budget_style_service.dart';
import '../services/category_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../screens/weekly_split_screen.dart';
import 'confirm_delete_dialog.dart';
import 'form_parts.dart';
import 'primary_button.dart';


Future<void> showBudgetFormSheet(
  BuildContext context, {
  Budget? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.resolveColor(AppColors.paper),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _BudgetForm(existing: existing),
  );
}

class _BudgetForm extends StatefulWidget {
  final Budget? existing;
  const _BudgetForm({this.existing});

  @override
  State<_BudgetForm> createState() => _BudgetFormState();
}

class _BudgetFormState extends State<_BudgetForm> {
  final _formKey = GlobalKey<FormState>();
  final _store = BudgetStore.instance;

  late final TextEditingController _amount;
  late final List<String> _categories;

  late String _category;
  late BudgetPeriod _period;
  late bool _alert;
  late int _alertThreshold;
  late BudgetGroup _group;
  bool _groupTouched = false;

  bool get _isEdit => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _categories = _store.availableCategories(keep: e?.category);
    _category = e?.category ?? _categories.first;
    _period = e?.period ?? BudgetPeriod.monthly;
    _alert = e?.alertEnabled ?? true;
    _alertThreshold = e?.alertThreshold ?? defaultBudgetAlertThreshold;
    _group = e?.group ?? BudgetStyleService.defaultGroupFor(_category);
    _groupTouched = e?.group != null;
    _amount = TextEditingController(
        text: e == null ? '' : e.amount.toStringAsFixed(2));
    // The style hint under the amount follows what the user types.
    _amount.addListener(() {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  double? _parse(String? v) =>
      double.tryParse((v ?? '').trim().replaceAll(',', ''));

  void _save() {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final old = widget.existing;
    final amount = _parse(_amount.text)!;

    // The weekly split only makes sense for the amount / period it was made
    // for. If either changed, drop it so the weeks never disagree with the
    // total (the user can split again from the form).
    final hadSplit = old?.weeklySplit != null;
    final keepSplit =
        hadSplit && old!.amount == amount && old.period == _period;

    // "spent" is not typed in: BudgetStore works it out from transactions.
    final b = Budget(
      id: old?.id ?? _store.newId(),
      category: _category,
      amount: amount,
      period: _period,
      alertEnabled: _alert,
      alertThreshold: _alertThreshold,
      weeklySplit: keepSplit ? old!.weeklySplit : null,
      group: (_groupTouched ||
              BudgetStyleService.current == BudgetStyle.rule503020)
          ? _group
          : old?.group,
    );

    final messenger = ScaffoldMessenger.of(context);
    _isEdit ? _store.update(b) : _store.add(b);
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(
      content: Text(
          _isEdit
              ? (hadSplit && !keepSplit
                  ? 'Budget updated. Weekly split was reset, set it again.'
                  : 'Budget updated')
              : 'Budget added',
          style: AppTheme.body(13, color: Colors.white)),
    ));
  }

  void _openSplit() {
    final nav = Navigator.of(context);
    final b = widget.existing!;
    nav.pop();
    nav.push(MaterialPageRoute(
      builder: (_) => WeeklySplitScreen(
        budget: b,
        spentByWeek: _store.spentByWeek(b),
      ),
    ));
  }

  Future<void> _delete() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    final confirmed = await showConfirmDeleteDialog(
      context,
      title: 'Delete this budget?',
      message: "This can't be undone. Transactions already\n"
          "logged under this category won't be affected.",
    );
    if (!confirmed) return;
    _store.delete(widget.existing!.id);
    nav.pop();
    messenger.showSnackBar(SnackBar(
      content: Text('Budget deleted',
          style: AppTheme.body(13, color: Colors.white)),
    ));
  }

  /// Extra fields / hints that depend on the budgeting style.
  List<Widget> _styleSection(String symbol) {
    final style = BudgetStyleService.current;
    final monthly = (_parse(_amount.text) ?? 0) * _period.monthlyFactor;
    final id = widget.existing?.id;
    final sage = AppTheme.resolveColor(AppColors.sage);
    final coral = AppTheme.resolveColor(AppColors.coral);
    final muted = AppTheme.resolveColor(AppColors.textMuted);
    String m(double v) => '$symbol ${formatMoney(v)}';

    String? hint;
    var color = muted;

    switch (style) {
      case BudgetStyle.rule503020:
        {
          final income = BudgetStyleService.monthlyIncome();
          if (income == null) {
            hint = 'Add your income on the Budget page to see the '
                '50 / 30 / 20 limits.';
          } else {
            final pct = _group == BudgetGroup.need
                ? BudgetStyleService.needsPercent
                : BudgetStyleService.wantsPercent;
            final cap = income * pct / 100;
            final used =
                BudgetStyleService.budgetedByGroup(_group, excludeId: id) +
                    monthly;
            hint = '${_group.label} limit ${m(cap)} ($pct% of income). '
                'Budgeted with this one: ${m(used)}.';
            color = used > cap ? coral : sage;
          }
        }
      case BudgetStyle.zeroBased:
        {
          final income = BudgetStyleService.monthlyIncome();
          if (income == null) {
            hint = 'Add your income on the Budget page to see what is left '
                'to assign.';
          } else {
            final left =
                income - BudgetStyleService.assignedMonthly(excludeId: id) -
                    monthly;
            if (left > 0.005) {
              hint = 'Left to assign after this: ${m(left)}';
              color = AppTheme.resolveColor(AppColors.gold);
            } else if (left < -0.005) {
              hint = 'Over-assigned by ${m(-left)}. Lower an amount.';
              color = coral;
            } else {
              hint = 'Fully assigned ✓';
              color = sage;
            }
          }
        }
      case BudgetStyle.payYourselfFirst:
        {
          final income = BudgetStyleService.monthlyIncome();
          if (income == null) {
            hint = 'Add your income on the Budget page to see what is '
                'spendable after saving.';
          } else {
            final pct = BudgetStyleService.savingsPercent;
            final spendable = income - income * pct / 100;
            final used =
                BudgetStyleService.assignedMonthly(excludeId: id) + monthly;
            hint = 'Spendable after saving $pct%: ${m(spendable)}. '
                'Budgeted with this one: ${m(used)}.';
            color = used > spendable ? coral : sage;
          }
        }
      case BudgetStyle.envelope:
        {
          hint = monthly > 0
              ? 'This is an envelope: when it is empty, stop spending on '
                  'this category or move money from another envelope.'
              : null;
        }
    }

    return [
      if (style == BudgetStyle.rule503020) ...[
        const FormLabel('GROUP'),
        Row(
          children: [
            for (final g in BudgetGroup.values) ...[
              Expanded(
                child: _GroupChip(
                  label: g.label,
                  selected: _group == g,
                  onTap: () => setState(() {
                    _group = g;
                    _groupTouched = true;
                  }),
                ),
              ),
              if (g != BudgetGroup.values.last) const SizedBox(width: 8),
            ],
          ],
        ),
        const SizedBox(height: 10),
      ],
      if (hint != null) ...[
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            hint,
            style: AppTheme.body(11.5, weight: FontWeight.w600, color: color),
          ),
        ),
        const SizedBox(height: 16),
      ] else
        const SizedBox(height: 4),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final symbol = currencySymbol();

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Handle + title
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
            child: Column(
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.resolveColor(AppColors.border),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _isEdit ? 'Edit budget' : 'Add budget',
                        style: AppTheme.heading(17),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppTheme.resolveColor(AppColors.paper),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
                        ),
                        child: Icon(Icons.close,
                            size: 16, color: AppTheme.resolveColor(AppColors.text)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          Divider(height: 1, color: AppTheme.resolveColor(AppColors.border)),

          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const FormLabel('CATEGORY'),
                    FormDropdown<String>(
                      value: _category,
                      items: _categories,
                      labelOf: (c) => c,
                      emoji: CategoryStore.instance.emojiFor(_category),
                      onChanged: (c) => setState(() {
                        _category = c;
                        if (!_groupTouched) {
                          _group = BudgetStyleService.defaultGroupFor(c);
                        }
                      }),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              FormLabel('BUDGET AMOUNT ($symbol)'),
                              FormInput.money(
                                controller: _amount,
                                hint: '0.00',
                                icon: Icons.attach_money,
                                validator: (v) {
                                  final n = _parse(v);
                                  if (n == null || n <= 0) {
                                    return 'Enter an amount';
                                  }
                                  return null;
                                },
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const FormLabel('PERIOD'),
                              FormDropdown<BudgetPeriod>(
                                value: _period,
                                items: BudgetPeriod.values,
                                labelOf: (p) => p.label,
                                onChanged: (p) =>
                                    setState(() => _period = p),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    ..._styleSection(symbol),
                    FormSwitchRow(
                      title: 'Alert at $_alertThreshold%',
                      subtitle: "Get notified when you're close to the limit",
                      value: _alert,
                      onChanged: (v) => setState(() => _alert = v),
                    ),
                    if (_alert) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (int i = 0;
                              i < budgetAlertThresholds.length;
                              i++) ...[
                            Expanded(
                              child: _ThresholdChip(
                                percent: budgetAlertThresholds[i],
                                selected: _alertThreshold ==
                                    budgetAlertThresholds[i],
                                onTap: () => setState(() =>
                                    _alertThreshold =
                                        budgetAlertThresholds[i]),
                              ),
                            ),
                            if (i != budgetAlertThresholds.length - 1)
                              const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ],
                    if (_isEdit &&
                        widget.existing!.period == BudgetPeriod.monthly) ...[
                      const SizedBox(height: 4),
                      Center(
                        child: TextButton.icon(
                          onPressed: _openSplit,
                          icon: Icon(Icons.calendar_view_week_outlined,
                              size: 16, color: AppTheme.resolveColor(AppColors.terracottaDark)),
                          label: Text(
                            'Split by week',
                            style: AppTheme.body(12.5,
                                weight: FontWeight.w700,
                                color: AppTheme.resolveColor(AppColors.terracottaDark)),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                  ],
                ),
              ),
            ),
          ),

          // Pinned buttons (Delete takes the place of Cancel; the X closes the sheet)
          Divider(height: 1, color: AppTheme.resolveColor(AppColors.border)),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            child: Column(
              children: [
                PrimaryButton(
                  label: 'Save budget',
                  color: AppTheme.resolveColor(AppColors.sage),
                  onPressed: _save,
                ),
                if (_isEdit) ...[
                  const SizedBox(height: 10),
                  PrimaryButton(
                    label: 'Delete budget',
                    color: AppTheme.resolveColor(AppColors.coral),
                    onPressed: _delete,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThresholdChip extends StatelessWidget {
  final int percent;
  final bool selected;
  final VoidCallback onTap;
  const _ThresholdChip({
    required this.percent,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? AppTheme.resolveColor(AppColors.terracotta) : AppTheme.resolveColor(AppColors.paper),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? AppTheme.resolveColor(AppColors.terracotta) : AppTheme.resolveColor(AppColors.border),
          ),
        ),
        child: Text(
          '$percent%',
          style: AppTheme.body(
            12.5,
            weight: FontWeight.w800,
            color: selected ? Colors.white : AppTheme.resolveColor(AppColors.text),
          ),
        ),
      ),
    );
  }
}

class _GroupChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _GroupChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(vertical: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? AppTheme.resolveColor(AppColors.terracotta)
              : AppTheme.resolveColor(AppColors.paper),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected
                ? AppTheme.resolveColor(AppColors.terracotta)
                : AppTheme.resolveColor(AppColors.border),
          ),
        ),
        child: Text(
          label,
          style: AppTheme.body(
            12.5,
            weight: FontWeight.w800,
            color: selected ? Colors.white : AppTheme.resolveColor(AppColors.text),
          ),
        ),
      ),
    );
  }
}