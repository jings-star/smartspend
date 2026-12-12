import 'package:flutter/material.dart';
import '../models/transaction_item.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../services/currency_data.dart';
import '../services/payment_repository.dart';
import '../widgets/primary_button.dart';

const _months = [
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

/// What the user chose on the details screen.
enum TransactionDetailAction { edit, delete }

/// Shown after tapping a transaction. Pops with a [TransactionDetailAction]
/// (or null if the user just goes back). The caller does the actual
/// editing / deleting.
class TransactionDetailsScreen extends StatelessWidget {
  const TransactionDetailsScreen({super.key, required this.item});

  final TransactionItem item;

  bool get _isExpense => item.type == TxType.expense;

  String get _amountLabel =>
      '${_isExpense ? '-' : '+'} ${Money.format(item.amount)}';

  String get _dateLabel {
    final d = item.date;
    final now = DateTime.now();
    final isToday =
        d.year == now.year && d.month == now.month && d.day == now.day;
    final base = isToday
        ? 'Today'
        : '${d.day} ${_months[d.month - 1]} ${d.year}';
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    final ap = d.hour >= 12 ? 'PM' : 'AM';
    return '$base, $h:$m $ap';
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.resolveColor(AppColors.paper),
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Warning icon
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: AppTheme.resolveColor(AppColors.coralTint),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.warning_amber_rounded,
                  size: 24,
                  color: AppTheme.resolveColor(AppColors.terracottaDark),
                ),
              ),

              const SizedBox(height: 14),

              // Dialog title
              Text(
                'Delete Transaction?',
                style: AppTheme.heading(20),
                textAlign: TextAlign.center,
              ),

              const SizedBox(height: 8),

              // Dialog description
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  'Are you sure you want to delete this transaction? '
                  'This action cannot be undone.',
                  textAlign: TextAlign.center,
                  style: AppTheme.body(12, color: AppTheme.resolveColor(AppColors.textMuted)),
                ),
              ),

              const SizedBox(height: 24),

              // Cancel button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: AppTheme.resolveColor(AppColors.paper),
                    side: BorderSide(color: AppTheme.resolveColor(AppColors.border)),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(25),
                    ),
                  ),
                  child: Text(
                    'Cancel',
                    style: AppTheme.body(
                      13,
                      weight: FontWeight.w700,
                      color: AppTheme.resolveColor(AppColors.text),
                    ),
                  ),
                ),
              ),

              const SizedBox(height: 12),

              // Delete button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: PrimaryButton(
                  label: 'Delete Transaction',
                  color: AppTheme.resolveColor(AppColors.coral),
                  onPressed: () => Navigator.pop(ctx, true),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    // Return the delete action to the previous screen
    if (ok == true && context.mounted) {
      Navigator.pop(context, TransactionDetailAction.delete);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hasReceipt = item.receiptPath != null && item.receiptPath!.isNotEmpty;
    final receiptName = hasReceipt ? item.receiptPath!.split('/').last : '';

    return Scaffold(
      backgroundColor: AppTheme.resolveColor(AppColors.background),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppTheme.resolveColor(AppColors.paper),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
                        ),
                        child: Icon(
                          Icons.chevron_left,
                          size: 20,
                          color: AppTheme.resolveColor(AppColors.text),
                        ),
                      ),
                    ),
                  ),
                  Text(
                    'Transaction Details',
                    style: AppTheme.heading(17, color: AppTheme.resolveColor(AppColors.text)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                children: [
                  Center(
                    child: Container(
                      width: 52,
                      height: 52,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AppTheme.resolveColor(AppColors.terracotta).withOpacity(0.18),
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        item.emoji,
                        style: const TextStyle(fontSize: 24),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Center(
                    child: Text(
                      _amountLabel,
                      style: AppTheme.heading(26, color: AppTheme.resolveColor(AppColors.text)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _card(
                    child: Column(
                      children: [
                        _row('Date', _chip(_dateLabel, icon: '📅')),
                        Divider(height: 1, color: AppTheme.resolveColor(AppColors.border)),
                        _row(
                          'Category',
                          _chip(item.category, icon: item.emoji),
                        ),
                        _row(
                          'Payment method',
                          _chip(PaymentRepository.instance.nameFor(item), icon: '👛'),
                        ),
                      ],
                    ),
                  ),
                  if (item.isSplit) ...[
                    const SizedBox(height: 12),
                    _card(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SPLIT INTO ${item.splitParts.length}',
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 0.6,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.resolveColor(AppColors.textFaint),
                            ),
                          ),
                          for (final p in item.splitParts) _splitRow(p),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  _card(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'NOTE',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 0.6,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.resolveColor(AppColors.textFaint),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          item.title,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.resolveColor(AppColors.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (hasReceipt) ...[
                    const SizedBox(height: 18),
                    Text(
                      'Receipt',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.resolveColor(AppColors.text),
                      ),
                    ),
                    const SizedBox(height: 8),
                    GestureDetector(
                      onTap: () {
                        /* TODO: open receipt viewer */
                      },
                      child: _card(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          children: [
                            Container(
                              width: 56,
                              height: 68,
                              decoration: BoxDecoration(
                                color: AppTheme.resolveColor(AppColors.border).withOpacity(0.6),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Icon(
                                Icons.receipt_long_outlined,
                                color: AppTheme.resolveColor(AppColors.textMuted),
                              ),
                            ),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                receiptName,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: AppTheme.resolveColor(AppColors.text),
                                ),
                              ),
                            ),
                            Icon(
                              Icons.chevron_right,
                              size: 18,
                              color: AppTheme.resolveColor(AppColors.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 28),
                  _button(
                    'Edit transaction',
                    AppTheme.resolveColor(AppColors.sage),
                    () => Navigator.pop(context, TransactionDetailAction.edit),
                  ),
                  const SizedBox(height: 14),
                  _button(
                    'Delete',
                    AppTheme.resolveColor(AppColors.coral),
                    () => _confirmDelete(context),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// One line of a split transaction: what it was and how much.
  Widget _splitRow(TransactionItem p) {
    final hasLabel = p.title.isNotEmpty && p.title != item.title;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              hasLabel ? p.title : p.category,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.resolveColor(AppColors.text),
              ),
            ),
          ),
          Text(
            Money.format(p.amount),
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppTheme.resolveColor(AppColors.text),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({
    required Widget child,
    EdgeInsets padding = const EdgeInsets.symmetric(horizontal: 16),
  }) {
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: AppTheme.resolveColor(AppColors.paper),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
      ),
      child: child,
    );
  }

  Widget _row(String label, Widget value) {
    return SizedBox(
      height: 54,
      child: Row(
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: AppTheme.resolveColor(AppColors.text),
            ),
          ),
          const Spacer(),
          value,
        ],
      ),
    );
  }

  Widget _chip(String text, {required String icon}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppTheme.resolveColor(AppColors.terracotta).withOpacity(0.15),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(icon, style: const TextStyle(fontSize: 11)),
          const SizedBox(width: 5),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: AppTheme.resolveColor(AppColors.terracottaDark),
            ),
          ),
        ],
      ),
    );
  }

  Widget _button(String label, Color color, VoidCallback onTap) {
    return SizedBox(
      height: 50,
      child: ElevatedButton(
        onPressed: onTap,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          foregroundColor: Colors.white,
          elevation: 6,
          shadowColor: color.withOpacity(0.4),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(25),
          ),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      ),
    );
  }
}