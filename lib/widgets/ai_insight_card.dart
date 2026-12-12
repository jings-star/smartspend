import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';


class AiInsightCard extends StatefulWidget {
  final List<String> insights;
  final bool collapsible;

  const AiInsightCard({
    super.key,
    required this.insights,
    this.collapsible = false,
  });

  @override
  State<AiInsightCard> createState() => _AiInsightCardState();
}

class _AiInsightCardState extends State<AiInsightCard> {
  bool _expanded = false;

  static const double _iconBox = 36;
  static const double _gap = 12;

  Widget _icon() => Container(
        width: _iconBox,
        height: _iconBox,
        decoration: BoxDecoration(
          color: AppTheme.resolveColor(AppColors.paper),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(
          Icons.auto_awesome,
          size: 18,
          color: AppTheme.resolveColor(AppColors.gold),
        ),
      );

  Widget _title() => Text(
        'SMART INSIGHT',
        style: AppTheme.body(
          11,
          weight: FontWeight.w800,
          color: AppTheme.resolveColor(AppColors.textMuted),
        ).copyWith(letterSpacing: 0.6),
      );

  Widget _sentences(Iterable<String> lines) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final line in lines)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(line, style: AppTheme.body(13).copyWith(height: 1.4)),
            ),
        ],
      );

  BoxDecoration _decoration() => BoxDecoration(
        color: AppTheme.resolveColor(AppColors.goldTint),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: AppTheme.resolveColor(AppColors.gold).withValues(alpha: 0.35),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final insights = widget.insights;
    if (insights.isEmpty) return const SizedBox.shrink();
    if (widget.collapsible) return _collapsible(insights);

    // Original layout (used by the Payment Methods screen).
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: _decoration(),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _icon(),
          const SizedBox(width: _gap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _title(),
                const SizedBox(height: 6),
                _sentences(insights),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _collapsible(List<String> insights) {
    final muted = AppTheme.resolveColor(AppColors.textMuted);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(22),
        onTap: () => setState(() => _expanded = !_expanded),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: _decoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Always visible: icon, title beside it, arrow.
              Row(
                children: [
                  _icon(),
                  const SizedBox(width: _gap),
                  Expanded(child: _title()),
                  AnimatedRotation(
                    turns: _expanded ? 0.5 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: Icon(Icons.keyboard_arrow_down, size: 22, color: muted),
                  ),
                ],
              ),
              // The message slides open under the title.
              AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: _expanded
                    ? Padding(
                        padding: const EdgeInsets.only(
                          top: 8,
                          left: _iconBox + _gap,
                        ),
                        child: _sentences(insights),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
      ),
    );
  }
}