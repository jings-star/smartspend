import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/budget.dart';
import '../models/recurring_transaction.dart'
    show categoryStyleFor, currencySymbol, formatMoney;
import '../services/budget_store.dart';
import '../services/financial_profile_store.dart';
import '../services/budget_style_service.dart';
import '../services/onboarding_repository.dart';
import '../services/preferences_store.dart';
import '../services/category_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/budget_assistant_sheet.dart';
import '../widgets/budget_form_sheet.dart';
import '../widgets/budget_style_card.dart';
import '../widgets/confirm_delete_dialog.dart';
import '../widgets/round_back_button.dart';
import '../widgets/style_recommendation_card.dart';

class BudgetScreen extends StatefulWidget {
  const BudgetScreen({super.key});

  @override
  State<BudgetScreen> createState() => _BudgetScreenState();
}

class _BudgetScreenState extends State<BudgetScreen> {
  final _store = BudgetStore.instance;
  final _search = TextEditingController();
  bool _searching = false;

  @override
  void initState() {
    super.initState();
    FinancialProfileStore.start();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) _search.clear();
    });
  }

  void _add() {
    if (_store.availableCategories().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Every category already has a budget',
            style: AppTheme.body(13, color: Colors.white),
          ),
        ),
      );
      return;
    }
    showBudgetFormSheet(context);
  }

  /// Swipe a budget to the left to delete it
  Widget _swipeToDelete(Budget b) {
    return Dismissible(
      key: ValueKey('budget-${b.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        color: AppTheme.resolveColor(AppColors.coral),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.delete_outline, color: Colors.white, size: 22),
            const SizedBox(width: 6),
            Text(
              'Delete',
              style: AppTheme.body(
                13,
                weight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ],
        ),
      ),
      // The row is removed by the store's update (not by the swipe itself),
      // so we delete here and answer false: the list then rebuilds without it.
      confirmDismiss: (_) async {
        final messenger = ScaffoldMessenger.of(context);
        final ok = await showConfirmDeleteDialog(
          context,
          title: 'Delete this budget?',
          message: "This can't be undone. Transactions already\n"
              "logged under this category won't be affected.",
        );
        if (!ok) return false;
        _store.delete(b.id);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              'Budget deleted',
              style: AppTheme.body(13, color: Colors.white),
            ),
          ),
        );
        return false;
      },
      child: _BudgetRow(budget: b),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.resolveColor(AppColors.background),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppTheme.resolveColor(AppColors.terracotta),
        foregroundColor: Colors.white,
        elevation: 4,
        shape: const CircleBorder(),
        onPressed: _add,
        child: const Icon(Icons.add, size: 28),
      ),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Listenable.merge([
            _store,
            _search,
            PreferencesStore.budgetStyle,
            PreferencesStore.savingsPercent,
            PreferencesStore.savedMonths,
            OnboardingRepository.instance,
          ]),
          builder: (context, _) {
            final all = _store.items;
            final q = _search.text.trim().toLowerCase();
            final shown = all
                .where((b) => q.isEmpty || b.category.toLowerCase().contains(q))
                .toList();

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 96),
              children: [
                _TopBar(
                  onSearch: _toggleSearch,
                  searching: _searching,
                  onAssistant: () =>
                      showBudgetAssistantSheet(context, budgets: _store.items),
                ),
                if (_searching) ...[
                  const SizedBox(height: 12),
                  _SearchField(controller: _search),
                ],
                const SizedBox(height: 16),
                _SummaryCard(budgets: all),
                const SizedBox(height: 12),
                BudgetStyleCard(budgets: all),
                // AI budget style recommender (from the K-Means profile).
                const StyleRecommendationCard(),
                const SizedBox(height: 22),
                Padding(
                  padding: const EdgeInsets.only(left: 4, bottom: 10),
                  child: Text(
                    'YOUR BUDGETS',
                    style: AppTheme.body(
                      10.5,
                      weight: FontWeight.w700,
                      color: AppTheme.resolveColor(AppColors.textMuted),
                    ),
                  ),
                ),
                if (all.isEmpty)
                  const _EmptyState(
                    title: 'No budgets yet',
                    message: 'Tap + to set a spending limit for a category.',
                  )
                else if (shown.isEmpty)
                  const _EmptyState(
                    title: 'No matches',
                    message: 'Try a different category name.',
                  )
                else
                  Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: AppTheme.resolveColor(AppColors.paper),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                        color: AppTheme.resolveColor(AppColors.border),
                      ),
                    ),
                    child: Column(
                      children: [
                        for (int i = 0; i < shown.length; i++) ...[
                          _swipeToDelete(shown[i]),
                          if (i != shown.length - 1)
                            Divider(
                              height: 1,
                              color: AppTheme.resolveColor(AppColors.border),
                            ),
                        ],
                      ],
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}

Color _statusColor(BudgetStatus s) => switch (s) {
  BudgetStatus.safe => AppTheme.resolveColor(AppColors.sage),
  BudgetStatus.warning => AppTheme.resolveColor(AppColors.gold),
  BudgetStatus.over => AppTheme.resolveColor(AppColors.coral),
};

class _TopBar extends StatelessWidget {
  final VoidCallback onSearch;
  final VoidCallback onAssistant;
  final bool searching;
  const _TopBar({
    required this.onSearch,
    required this.onAssistant,
    required this.searching,
  });

  @override
  Widget build(BuildContext context) {
    Widget square({
      required IconData icon,
      required VoidCallback onTap,
      Color? fill,
      Color? iconColor,
      Color? line,
    }) {
      fill ??= AppTheme.resolveColor(AppColors.paper);
      iconColor ??= AppTheme.resolveColor(AppColors.text);
      return GestureDetector(
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: line ?? AppTheme.resolveColor(AppColors.border),
            ),
          ),
          child: Icon(icon, size: 19, color: iconColor),
        ),
      );
    }

    return SizedBox(
      height: 36,
      child: Stack(
        alignment: Alignment.center,
        children: [
//           const Align(
//             alignment: Alignment.centerLeft,
//             child: RoundBackButton(),
//           ),
          Text('Budgets', style: AppTheme.heading(20)),
          Align(
            alignment: Alignment.centerRight,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                square(
                  icon: searching ? Icons.close : Icons.search,
                  onTap: onSearch,
                  fill: searching
                      ? AppTheme.resolveColor(AppColors.terracottaTint)
                      : AppTheme.resolveColor(AppColors.paper),
                ),
                const SizedBox(width: 8),
                square(
                  icon: Icons.auto_awesome,
                  onTap: onAssistant,
                  fill: AppTheme.resolveColor(AppColors.terracotta),
                  iconColor: Colors.white,
                  line: AppTheme.resolveColor(AppColors.terracotta),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  const _SearchField({required this.controller});

  OutlineInputBorder _b(Color c) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: c),
  );

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: true,
      cursorColor: AppTheme.resolveColor(AppColors.terracotta),
      style: AppTheme.body(13),
      decoration: InputDecoration(
        hintText: 'Search budgets...',
        hintStyle: AppTheme.body(
          13,
          color: AppTheme.resolveColor(AppColors.textFaint),
        ),
        filled: true,
        fillColor: AppTheme.resolveColor(AppColors.paper),
        prefixIcon: Icon(
          Icons.search,
          size: 18,
          color: AppTheme.resolveColor(AppColors.terracottaDark),
        ),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: _b(AppTheme.resolveColor(AppColors.border)),
        enabledBorder: _b(AppTheme.resolveColor(AppColors.border)),
        focusedBorder: _b(AppTheme.resolveColor(AppColors.terracotta)),
      ),
    );
  }
}

class _SummaryCard extends StatelessWidget {
  final List<Budget> budgets;
  const _SummaryCard({required this.budgets});

  @override
  Widget build(BuildContext context) {
    // Everything is converted to a per-month figure.
    double total = 0, spent = 0;
    for (final b in budgets) {
      total += b.amount * b.period.monthlyFactor;
      spent += b.spent * b.period.monthlyFactor;
    }
    final left = total - spent;
    final overCount = budgets
        .where((b) => b.status == BudgetStatus.over)
        .length;
    final usedFraction = total <= 0 ? 0.0 : spent / total;
    final symbol = currencySymbol();

    final leftText = left >= 0
        ? '$symbol ${formatMoney(left)} left'
        : '$symbol ${formatMoney(-left)} over';

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              AppTheme.resolveColor(AppColors.terracotta),
              AppTheme.resolveColor(AppColors.terracottaDark),
            ],
          ),
        ),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              right: -50,
              top: -56,
              child: Container(
                width: 130,
                height: 130,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: Colors.white.withValues(alpha: 0.12),
                ),
              ),
            ),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'TOTAL BUDGETED THIS MONTH',
                  style: AppTheme.body(
                    10.5,
                    weight: FontWeight.w700,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$symbol ${formatMoney(total)}',
                  style: AppTheme.heading(30, color: Colors.white),
                ),
                const SizedBox(height: 4),
                Text(
                  '$symbol ${formatMoney(spent)} spent · $leftText',
                  style: AppTheme.body(
                    11,
                    color: Colors.white.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 12),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: usedFraction.clamp(0.0, 1.0),
                    minHeight: 6,
                    backgroundColor: Colors.white.withValues(alpha: 0.25),
                    valueColor: const AlwaysStoppedAnimation(Colors.white),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    _Stat(value: '${budgets.length}', label: 'BUDGETS'),
                    const SizedBox(width: 22),
                    _Stat(value: '$overCount', label: 'OVER LIMIT'),
                    const SizedBox(width: 22),
                    _Stat(
                      value: '${(usedFraction * 100).round()}%',
                      label: 'USED',
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final String value;
  final String label;
  const _Stat({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          value,
          style: AppTheme.body(
            14,
            weight: FontWeight.w800,
            color: Colors.white,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: AppTheme.body(
            9.5,
            weight: FontWeight.w700,
            color: Colors.white.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }
}

class _BudgetRow extends StatelessWidget {
  final Budget budget;
  const _BudgetRow({required this.budget});

  @override
  Widget build(BuildContext context) {
    final style = categoryStyleFor(budget.category);
    final color = _statusColor(budget.status);
    final symbol = currencySymbol();
    final envelope = BudgetStyleService.current == BudgetStyle.envelope;
    final groupText = BudgetStyleService.current == BudgetStyle.rule503020
        ? ' · ${BudgetStyleService.groupOfBudget(budget).label}'
        : '';

    return InkWell(
      borderRadius: BorderRadius.circular(22),
      onTap: () => showBudgetFormSheet(context, existing: budget),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
        child: Column(
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: style.tint,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    CategoryStore.instance.emojiFor(budget.category),
                    style: const TextStyle(fontSize: 20),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        budget.category,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(13.5, weight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${budget.period.label} budget$groupText',
                        style: AppTheme.body(
                          10.5,
                          color: AppTheme.resolveColor(AppColors.textMuted),
                          weight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                envelope
                    ? _EnvelopeRight(budget: budget)
                    : Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$symbol ${formatMoney(budget.spent)}',
                            style: AppTheme.body(12.5, weight: FontWeight.w800),
                          ),
                          TextSpan(
                            text: ' / ${formatMoney(budget.amount)}',
                            style: AppTheme.body(
                              10.5,
                              color: AppTheme.resolveColor(AppColors.textMuted),
                              weight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${budget.percent}%',
                      style: AppTheme.body(
                        11,
                        weight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: math.min(budget.progress, 1.0),
                minHeight: 5,
                backgroundColor: AppTheme.resolveColor(
                  AppTheme.resolveColor(AppColors.backgroundDeep),
                ),
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
            if (BudgetStore.instance.weekStatus(budget) != null) ...[
              const SizedBox(height: 8),
              _WeekLine(budget: budget),
            ],
          ],
        ),
      ),
    );
  }
}

/// Envelope Method
class _EnvelopeRight extends StatelessWidget {
  final Budget budget;
  const _EnvelopeRight({required this.budget});

  @override
  Widget build(BuildContext context) {
    final symbol = currencySymbol();
    final left = budget.amount - budget.spent;
    final empty = budget.progress >= 1;
    final color = empty
        ? AppTheme.resolveColor(AppColors.coral)
        : _statusColor(budget.status);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Text(
          left >= 0
              ? '$symbol ${formatMoney(left)} left'
              : '$symbol ${formatMoney(-left)} over',
          style: AppTheme.body(12.5, weight: FontWeight.w800, color: color),
        ),
        const SizedBox(height: 3),
        Text(
          empty ? 'EMPTY' : 'of $symbol ${formatMoney(budget.amount)}',
          style: AppTheme.body(
            10.5,
            weight: FontWeight.w700,
            color: empty ? color : AppTheme.resolveColor(AppColors.textMuted),
          ),
        ),
      ],
    );
  }
}

///  weekly split.
class _WeekLine extends StatelessWidget {
  final Budget budget;
  const _WeekLine({required this.budget});

  @override
  Widget build(BuildContext context) {
    final store = BudgetStore.instance;
    final alloc = store.weekAllocation(budget) ?? 0;
    final spent = store.weekSpent(budget);
    final status = store.weekStatus(budget) ?? BudgetStatus.safe;
    final left = alloc - spent;
    final symbol = currencySymbol();
    final week = BudgetStore.weekIndexOf(DateTime.now()) + 1;

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          'Week $week',
          style: AppTheme.body(
            10.5,
            weight: FontWeight.w600,
            color: AppTheme.resolveColor(AppColors.textMuted),
          ),
        ),
        Text(
          left >= 0
              ? '$symbol ${formatMoney(left)} left this week'
              : '$symbol ${formatMoney(-left)} over this week',
          style: AppTheme.body(
            10.5,
            weight: FontWeight.w700,
            color: _statusColor(status),
          ),
        ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  final String title;
  final String message;
  const _EmptyState({required this.title, required this.message});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Column(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: AppTheme.resolveColor(AppColors.terracottaTint),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                Icons.pie_chart_outline,
                color: AppTheme.resolveColor(AppColors.terracottaDark),
              ),
            ),
            const SizedBox(height: 14),
            Text(title, style: AppTheme.heading(16)),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: AppTheme.body(
                12,
                color: AppTheme.resolveColor(AppColors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}