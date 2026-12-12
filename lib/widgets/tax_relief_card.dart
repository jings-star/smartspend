import 'package:flutter/material.dart';

import '../services/tax_summary.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'dashboard_data.dart';
import 'slim_progress_bar.dart';


class TaxReliefCard extends StatelessWidget {
  const TaxReliefCard({super.key, required this.summary, required this.onTap});

  final TaxSummary summary;
  final VoidCallback onTap;

  Color _c(Color c) => AppTheme.resolveColor(c);

  @override
  Widget build(BuildContext context) {
    final r = summary.result;
    final claimed = summary.used.fold(0.0, (s, x) => s + x.counted);
    final room = summary.roomLeft();

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
        decoration: BoxDecoration(
          color: _c(AppColors.paper),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: _c(AppColors.border)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'TAX RELIEF ${summary.year}',
                    style: AppTheme.body(
                      10,
                      weight: FontWeight.w800,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right,
                  size: 20,
                  color: _c(AppColors.textFaint),
                ),
              ],
            ),
            const SizedBox(height: 6),
            if (!summary.hasRecords)
              Padding(
                padding: const EdgeInsets.only(right: 4, bottom: 2),
                child: Text(
                  'No tax reliefs recorded for ${summary.year} yet. '
                  'Tap to open the Tax Relief Planner.',
                  style: AppTheme.body(12, color: AppColors.textMuted),
                ),
              )
            else ...[
              Row(
                children: [
                  _stat('CLAIMED', fmtMoney(claimed), AppColors.text),
                  _stat('EST. TAX', fmtMoney(r.taxPayable),
                      AppColors.terracottaDark),
                  _stat('TAX SAVED', fmtMoney(r.taxSaved < 0 ? 0 : r.taxSaved),
                      AppColors.sage),
                ],
              ),
              if (r.income <= 0)
                _note('Add your income (or record income transactions) to see '
                    'the tax estimate.'),
              if (r.taxPaid > 0) _balanceLine(r.balance, r.taxPaid),
              if (room.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'ROOM LEFT',
                  style: AppTheme.body(
                    10,
                    weight: FontWeight.w800,
                    color: AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 6),
                for (final row in room) _roomRow(row),
              ],
            ],
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: AppTheme.body(
              9,
              weight: FontWeight.w800,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: AppTheme.heading(18, color: color)),
          ),
        ],
      ),
    );
  }

  Widget _note(String s) => Padding(
        padding: const EdgeInsets.only(top: 6, right: 4),
        child: Text(s, style: AppTheme.body(10, color: AppColors.textFaint)),
      );

  Widget _balanceLine(double balance, double paid) {
    final owe = balance > 0.5;
    final refund = balance < -0.5;
    final text = owe
        ? 'Paid ${fmtMoney(paid)} so far, still to pay ${fmtMoney(balance)}'
        : refund
            ? 'Paid ${fmtMoney(paid)} so far, refund expected '
                '${fmtMoney(-balance)}'
            : 'Paid ${fmtMoney(paid)} so far, nothing more to pay';
    return Padding(
      padding: const EdgeInsets.only(top: 8, right: 4),
      child: Text(
        text,
        style: AppTheme.body(
          11,
          weight: FontWeight.w700,
          color: owe ? AppColors.terracottaDark : AppColors.sage,
        ),
      ),
    );
  }

  Widget _roomRow(TaxReliefRow row) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, right: 4),
      child: Row(
        children: [
          Text(row.relief.emoji, style: const TextStyle(fontSize: 16)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  row.relief.name,
                  overflow: TextOverflow.ellipsis,
                  style: AppTheme.body(11, weight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                SlimProgressBar(
                  value: row.progress,
                  color: AppColors.sage,
                  height: 5,
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Text(
            '${fmtMoney(row.remaining!)} left',
            style: AppTheme.body(
              10,
              weight: FontWeight.w700,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
