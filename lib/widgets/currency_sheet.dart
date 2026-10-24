import 'package:flutter/material.dart';

import '../services/currency_data.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'primary_button.dart';

/// Opens the currency picker. Returns the chosen code (e.g. "USD"),
/// or null if the user closed it.
Future<String?> showCurrencySheet(
  BuildContext context, {
  required String selected,
}) {
  return showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppTheme.resolveColor(AppColors.paper),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _CurrencySheet(selected: selected),
  );
}

class _CurrencySheet extends StatefulWidget {
  final String selected;
  const _CurrencySheet({required this.selected});

  @override
  State<_CurrencySheet> createState() => _CurrencySheetState();
}

class _CurrencySheetState extends State<_CurrencySheet> {
  final _search = TextEditingController();
  late String _selected = widget.selected;
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<CurrencyInfo> get _filtered {
    final q = _query.trim().toLowerCase();
    if (q.isEmpty) return kCurrencies;
    return kCurrencies
        .where((c) =>
            c.name.toLowerCase().contains(q) ||
            c.code.toLowerCase().contains(q))
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final list = _filtered;

    return Padding(
      // lift the sheet above the keyboard
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: media.size.height * 0.85),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // drag handle
                Center(
                  child: Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppTheme.resolveColor(AppColors.backgroundDeep),
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),

                // title + close
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Preferred currency',
                        style: AppTheme.heading(20),
                      ),
                    ),
                    InkWell(
                      onTap: () => Navigator.pop(context),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: AppTheme.resolveColor(AppColors.backgroundDeep),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(Icons.close,
                            size: 18, color: AppTheme.resolveColor(AppColors.textMuted)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Amounts across SmartSpend display in this currency.',
                  style: AppTheme.body(12.5, color: AppTheme.resolveColor(AppColors.textMuted)),
                ),
                const SizedBox(height: 14),

                // search
                Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  decoration: BoxDecoration(
                    color: AppTheme.resolveColor(AppColors.paper),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
                  ),
                  child: TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v),
                    cursorColor: AppTheme.resolveColor(AppColors.terracotta),
                    style: AppTheme.body(13, weight: FontWeight.w700),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: 'Search currency...',
                      hintStyle:
                          AppTheme.body(14, color: AppTheme.resolveColor(AppColors.textFaint)),
                    ),
                  ),
                ),
                const SizedBox(height: 14),

                // list
                Flexible(
                  child: Container(
                    decoration: BoxDecoration(
                      color: AppTheme.resolveColor(AppColors.paper),
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
                    ),
                    child: list.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.all(24),
                            child: Center(
                              child: Text(
                                'No currency found',
                                style: AppTheme.body(13,
                                    color: AppTheme.resolveColor(AppColors.textMuted)),
                              ),
                            ),
                          )
                        : ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: ListView.separated(
                              shrinkWrap: true,
                              padding: EdgeInsets.zero,
                              itemCount: list.length,
                              separatorBuilder: (_, __) => Divider(
                                height: 1,
                                indent: 16,
                                endIndent: 16,
                                color: AppTheme.resolveColor(AppColors.border),
                              ),
                              itemBuilder: (_, i) => _row(list[i]),
                            ),
                          ),
                  ),
                ),
                const SizedBox(height: 16),

                PrimaryButton(
                  label: 'Confirm',
                  color: AppTheme.resolveColor(AppColors.sage),
                  loading: false,
                  onPressed: () => Navigator.pop(context, _selected),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(CurrencyInfo c) {
    final isSelected = c.code == _selected;
    return InkWell(
      onTap: () => setState(() => _selected = c.code),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            // flag
            Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(
                color: AppTheme.resolveColor(AppColors.backgroundDeep),
                borderRadius: BorderRadius.circular(14),
              ),
              alignment: Alignment.center,
              child: Text(c.flag, style: const TextStyle(fontSize: 26)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(c.name,
                      style: AppTheme.body(14, weight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(c.code,
                      style:
                          AppTheme.body(11.5, color: AppTheme.resolveColor(AppColors.textMuted))),
                ],
              ),
            ),
            if (isSelected)
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: AppTheme.resolveColor(AppColors.terracotta),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.check, size: 16, color: Colors.white),
              ),
          ],
        ),
      ),
    );
  }
}