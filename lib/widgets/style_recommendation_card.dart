import 'package:flutter/material.dart';

import '../services/budget_style_service.dart';
import '../services/financial_profile_store.dart';
import '../services/preferences_store.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';


class StyleRecommendationCard extends StatefulWidget {
  const StyleRecommendationCard({super.key});

  @override
  State<StyleRecommendationCard> createState() =>
      _StyleRecommendationCardState();
}

class _StyleRecommendationCardState extends State<StyleRecommendationCard> {
  /// The style the user tapped "Not now" on (hidden until a different one comes).
  String? _dismissed;

  Future<void> _apply(String title) async {
    PreferencesStore.budgetStyle.value = title;
    await PreferencesStore.save();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Budgeting style changed to $title',
          style: AppTheme.body(13, color: Colors.white),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([
        FinancialProfileStore.profile,
        PreferencesStore.budgetStyle,
      ]),
      builder: (_, __) {
        final p = FinancialProfileStore.profile.value;
        if (p == null) return const SizedBox.shrink();

        final rec = p.recommendedStyle;
        if (rec == null || rec.isEmpty) {
          // Not enough data yet: say what is needed instead of showing nothing.
          if (p.label != 'Getting Started') return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(top: 12),
            child: _hint(),
          );
        }

        final current = PreferencesStore.budgetStyle.value;
        final same = rec == current;
        if (!same && _dismissed == rec) return const SizedBox.shrink();

        return Padding(
          padding: const EdgeInsets.only(top: 12),
          child: _card(
            profileLabel: p.label,
            style: BudgetStyleX.fromName(rec),
            reason: p.styleReason,
            same: same,
          ),
        );
      },
    );
  }

  Widget _hint() {
    final muted = AppTheme.resolveColor(AppColors.textMuted);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.resolveColor(AppColors.goldTint),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppTheme.resolveColor(AppColors.gold).withValues(alpha: 0.35),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.auto_awesome,
              size: 18, color: AppTheme.resolveColor(AppColors.gold)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Log your income and at least 3 expenses this month to get an '
              'AI budgeting style recommendation.',
              style: AppTheme.body(12, color: muted).copyWith(height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  Widget _card({
    required String profileLabel,
    required BudgetStyle style,
    required String reason,
    required bool same,
  }) {
    final muted = AppTheme.resolveColor(AppColors.textMuted);
    final gold = AppTheme.resolveColor(AppColors.gold);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.resolveColor(AppColors.goldTint),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: gold.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: AppTheme.resolveColor(AppColors.paper),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(Icons.auto_awesome, size: 18, color: gold),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      same ? 'YOUR STYLE FITS YOU' : 'AI STYLE RECOMMENDATION',
                      style: AppTheme.body(
                        11,
                        weight: FontWeight.w800,
                        color: muted,
                      ).copyWith(letterSpacing: 0.6),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Based on your profile: $profileLabel',
                      style: AppTheme.body(11, color: muted),
                    ),
                  ],
                ),
              ),
              if (same) Icon(Icons.check_circle, size: 20, color: gold),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Text(style.emoji, style: const TextStyle(fontSize: 22)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(style.title,
                        style: AppTheme.body(14, weight: FontWeight.w800)),
                    const SizedBox(height: 2),
                    Text(style.tagline, style: AppTheme.body(11, color: muted)),
                  ],
                ),
              ),
            ],
          ),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(reason, style: AppTheme.body(13).copyWith(height: 1.4)),
          ],
          if (!same) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor:
                          AppTheme.resolveColor(AppColors.terracotta),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: () => _apply(style.title),
                    child: const Text('Use this style'),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => setState(() => _dismissed = style.title),
                  child: Text('Not now', style: AppTheme.body(13, color: muted)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
