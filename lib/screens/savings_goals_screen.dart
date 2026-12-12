import 'package:flutter/material.dart';
import '../models/app_notification.dart';
import '../models/savings_goal.dart';
import '../services/push_notification_service.dart';
import '../services/savings_goal_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/outline_action_button.dart';
import '../widgets/primary_button.dart';
import 'goal_assistant_sheet.dart';
import 'goal_form_sheet.dart';
import 'goal_remove_sheet.dart';
import '../utils/money_input_formatter.dart';

class SavingsGoalsScreen extends StatefulWidget {
  const SavingsGoalsScreen({super.key});

  @override
  State<SavingsGoalsScreen> createState() => _SavingsGoalsScreenState();
}

class _SavingsGoalsScreenState extends State<SavingsGoalsScreen> {
  // Goals now come from Firestore (logged in) or memory (guest).
  final _repo = SavingsGoalRepository.instance;

  List<SavingsGoal> get _goals => _repo.items;
  List<SavingsGoal> get _inProgress =>
      _goals.where((g) => !g.isCompleted).toList();
  List<SavingsGoal> get _completed =>
      _goals.where((g) => g.isCompleted).toList();

  // ---------- actions ----------

  /// Runs a save/delete and shows a message if it fails.
  Future<void> _run(Future<void> Function() action) async {
    try {
      await action();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save changes: $e')));
    }
  }

  Future<void> _create() async {
    final g = await showGoalFormSheet(context);
    if (g != null) await _run(() => _repo.add(g));
  }

  Future<void> _edit(SavingsGoal goal) async {
    final g = await showGoalFormSheet(context, initial: goal);
    if (g == null) return;
    await _run(() => _repo.update(_withCompletion(g)));
  }

  Future<void> _remove(SavingsGoal goal) async {
    final ok = await showGoalRemoveSheet(context, goal);
    if (ok) await _run(() => _repo.delete(goal.id));
  }

  /// Tap a card to record money saved towards it.
  Future<void> _addSavings(SavingsGoal goal) async {
    final amount = await showDialog<double>(
      context: context,
      builder: (_) => _AddAmountDialog(goalName: goal.name),
    );
    if (amount == null) return;

    final needed = goal.remaining; // what the goal still needs (before adding)
    final updated = goal.copyWith(saved: goal.saved + amount);
    await _run(() async {
      // Saves the new amount AND a GOAL_CONTRIBUTION record.
      await _repo.addFunds(goal, amount);
      _notifyProgress(goal, updated);
      _notifyExtra(goal, amount, needed);
    });
  }

  /// Stamps completedDate when a goal is reached.
  SavingsGoal _withCompletion(SavingsGoal g) =>
      g.isCompleted && g.completedDate == null
      ? g.copyWith(completedDate: DateTime.now())
      : g;

  /// Creates a notification when a goal is reached or passes the halfway mark.
  void _notifyProgress(SavingsGoal before, SavingsGoal after) {
    final store = NotificationStore.instance;

    if (!before.isCompleted && after.isCompleted) {
      store.add(
        AppNotification(
          id: store.newId(),
          title: 'Goal reached',
          body:
              'You reached your ${after.name} goal of ${fmtRm(after.target)}. Well done!',
          emoji: '🎉',
          severity: NotifSeverity.success,
          createdAt: DateTime.now(),
        ),
      );
    } else if (before.progress < 0.5 && after.progress >= 0.5) {
      store.add(
        AppNotification(
          id: store.newId(),
          title: 'Goal progress',
          body:
              "You're ${(after.progress * 100).round()}% of the way to ${after.name}.",
          emoji: '🎯',
          severity: NotifSeverity.success,
          createdAt: DateTime.now(),
        ),
      );
    }
  }

  /// The user added MORE than the goal still needs (for example the goal needs
  /// RM4,000 and RM5,000 is added). The money is still saved, but a message
  /// tells the user that less was enough: a heads-up from the top of the phone
  /// and a Success notification in the Notifications list.
  void _notifyExtra(SavingsGoal goal, double amount, double needed) {
    final extra = amount - needed;
    if (needed <= 0 || extra <= 0.005) return;

    final store = NotificationStore.instance;
    final n = AppNotification(
      id: '${store.newId()}x',
      title: 'Goal is achieved!',
      body:
          '${fmtRm(needed)} was enough to complete ${goal.name}. '
          'You added ${fmtRm(amount)}, so ${fmtRm(extra)} is extra.',
      emoji: '💡',
      severity: NotifSeverity.success,
      createdAt: DateTime.now(),
    );
    // Only when Success notifications are on and not snoozed.
    if (store.add(n)) PushNotificationService.instance.show(n, force: true);
  }

  // ---------- build ----------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: ListenableBuilder(
          listenable: _repo,
          builder: (context, _) {
            final goals = _goals;
            final inProgress = _inProgress;
            final completed = _completed;

            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
              children: [
                Text('Savings Goals', style: AppTheme.heading(26)),
                const SizedBox(height: 4),
                Text(
                  'Set a target, and watch your progress grow.',
                  style: AppTheme.body(12, color: AppColors.textMuted),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: ElevatedButton.icon(
                          onPressed: _create,
                          icon: const Icon(Icons.add, size: 20),
                          label: Text(
                            'New Savings Goal',
                            style: AppTheme.body(
                              14,
                              weight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.terracotta,
                            foregroundColor: Colors.white,
                            elevation: 4,
                            shadowColor: AppColors.terracotta.withOpacity(0.4),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: () => showGoalAssistantSheet(context, goals),
                      child: Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: AppTheme.resolveColor(AppColors.terracotta),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: AppTheme.resolveColor(AppColors.terracotta),
                          ),
                        ),
                        child: const Icon(
                          Icons.auto_awesome,
                          size: 22,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                if (goals.isEmpty) ...[
                  const SizedBox(height: 60),
                  Center(
                    child: Text(
                      'No goals yet. Tap "New Savings Goal" to start.',
                      textAlign: TextAlign.center,
                      style: AppTheme.body(13, color: AppColors.textMuted),
                    ),
                  ),
                ],
                if (inProgress.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  _section('IN PROGRESS'),
                  for (final g in inProgress) _inProgressCard(g),
                ],
                if (completed.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _section('COMPLETED'),
                  for (final g in completed) _completedCard(g),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _section(String s) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      s,
      style: AppTheme.body(
        11,
        weight: FontWeight.w800,
        color: AppColors.textMuted,
      ),
    ),
  );

  Widget _iconBox(SavingsGoal g) => Container(
    width: 44,
    height: 44,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: g.category.tint,
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(g.category.emoji, style: const TextStyle(fontSize: 20)),
  );

  Widget _bar(double value, Color color) => ClipRRect(
    borderRadius: BorderRadius.circular(4),
    child: LinearProgressIndicator(
      value: value,
      minHeight: 7,
      backgroundColor: AppColors.border,
      valueColor: AlwaysStoppedAnimation(color),
    ),
  );

  Widget _cardShell({required Widget child, VoidCallback? onTap}) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Material(
      color: AppColors.paper,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: child,
        ),
      ),
    ),
  );

  Widget _inProgressCard(SavingsGoal g) {
    final color = g.progress >= 0.5 ? AppColors.sage : AppColors.gold;
    final pct = (g.progress * 100).round();
    return _cardShell(
      onTap: () => _addSavings(g),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _iconBox(g),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        g.name,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(14, weight: FontWeight.w800),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _edit(g),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4),
                        child: Icon(
                          Icons.edit,
                          size: 16,
                          color: AppColors.textFaint,
                        ),
                      ),
                    ),
                    GestureDetector(
                      onTap: () => _remove(g),
                      child: const Padding(
                        padding: EdgeInsets.only(left: 4),
                        child: Icon(
                          Icons.delete,
                          size: 16,
                          color: AppColors.textFaint,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Target: ${fmtRm(g.target)} · by ${fmtDate(g.targetDate)}',
                  style: AppTheme.body(11, color: AppColors.textMuted),
                ),
                const SizedBox(height: 10),
                _bar(g.progress, color),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Text(
                      '$pct% complete',
                      style: AppTheme.body(
                        11,
                        weight: FontWeight.w800,
                        color: color,
                      ),
                    ),
                    const Spacer(),
                    Text(
                      '${fmtRm(g.remaining)} to go',
                      style: AppTheme.body(
                        11,
                        weight: FontWeight.w600,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _completedCard(SavingsGoal g) {
    final done = g.completedDate ?? g.targetDate;
    return _cardShell(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _iconBox(g),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        g.name,
                        overflow: TextOverflow.ellipsis,
                        style: AppTheme.body(14, weight: FontWeight.w800),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.sage.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: AppColors.sage.withOpacity(0.4),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check,
                            size: 12,
                            color: AppColors.sage,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Goal reached',
                            style: AppTheme.body(
                              10,
                              weight: FontWeight.w700,
                              color: AppColors.sage,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'Saved ${fmtRm(g.saved)} · completed ${fmtMonthYear(done)}',
                  style: AppTheme.body(11, color: AppColors.textMuted),
                ),
                const SizedBox(height: 10),
                _bar(1, AppColors.sage),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pop-up for "Add to <goal>". It owns its text controller, so the
/// controller is only disposed after the pop-up has fully closed.
class _AddAmountDialog extends StatefulWidget {
  const _AddAmountDialog({required this.goalName});
  final String goalName;

  @override
  State<_AddAmountDialog> createState() => _AddAmountDialogState();
}

class _AddAmountDialogState extends State<_AddAmountDialog> {
  final _ctrl = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _submit() {
    final v = double.tryParse(_ctrl.text.trim());
    if (v == null || v <= 0) {
      setState(() => _error = 'Enter an amount greater than 0');
      return;
    }
    Navigator.pop(context, v);
  }

  OutlineInputBorder _border(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(14),
    borderSide: BorderSide(color: color),
  );

  @override
  Widget build(BuildContext context) {
    final border = AppTheme.resolveColor(AppColors.border);
    final terracotta = AppTheme.resolveColor(AppColors.terracotta);

    return Dialog(
      backgroundColor: AppTheme.resolveColor(AppColors.paper),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppTheme.resolveColor(AppColors.sageTint),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.savings_outlined,
                  size: 20,
                  color: AppTheme.resolveColor(AppColors.sage),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Add to ${widget.goalName}',
              textAlign: TextAlign.center,
              style: AppTheme.heading(17),
            ),

            const SizedBox(height: 18),
            Text('Amount', style: AppTheme.body(13, weight: FontWeight.w700)),
            const SizedBox(height: 8),
            TextField(
              controller: _ctrl,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: [moneyFormatter],
              textInputAction: TextInputAction.done,
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              onSubmitted: (_) => _submit(),
              style: AppTheme.body(14),
              cursorColor: terracotta,
              decoration: InputDecoration(
                hintText: '0.00',
                hintStyle: AppTheme.body(
                  14,
                  color: AppTheme.resolveColor(AppColors.textFaint),
                ),
                prefixText: 'RM ',
                prefixStyle: AppTheme.body(
                  14,
                  weight: FontWeight.w700,
                  color: AppTheme.resolveColor(AppColors.terracottaDark),
                ),
                errorText: _error,
                filled: true,
                fillColor: AppTheme.resolveColor(AppColors.paper),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
                enabledBorder: _border(border),
                focusedBorder: _border(terracotta),
                errorBorder: _border(AppTheme.resolveColor(AppColors.coral)),
                focusedErrorBorder: _border(
                  AppTheme.resolveColor(AppColors.coral),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlineActionButton(
                    label: 'Cancel',
                    borderColor: border,
                    textColor: AppTheme.resolveColor(AppColors.text),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PrimaryButton(
                    label: 'Add',
                    color: AppTheme.resolveColor(AppColors.sage),
                    onPressed: _submit,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}