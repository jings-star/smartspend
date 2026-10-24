import 'package:flutter/material.dart';

import '../services/preferences_store.dart';
import '../services/user_type_actions.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/currency_sheet.dart';
import '../widgets/round_back_button.dart';

class PreferencesScreen extends StatelessWidget {
  const PreferencesScreen({super.key});

  static const _roles = ['Student', 'Working Adult'];
  static const _styles = PreferencesStore.budgetStyles;

  static const _themes = ['Light', 'Dark'];

  Future<void> _pickCurrency(BuildContext context) async {
    final picked = await showCurrencySheet(
      context,
      selected: PreferencesStore.currency.value,
    );
    if (picked != null) {
      PreferencesStore.currency.value = picked;
      PreferencesStore.save();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<String>(
      valueListenable: PreferencesStore.theme,
      builder: (context, _, __) => Scaffold(
        backgroundColor: AppTheme.resolveColor(AppColors.background),
        body: SafeArea(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            children: [
              SizedBox(
                height: 36,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: RoundBackButton(),
                    ),
                    Text('Preferences', style: AppTheme.heading(17)),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Preferred currency
              _Card(
                title: 'Preferred currency',
                icon: Icons.payments_outlined,
                tint: AppTheme.resolveColor(AppColors.sageTint),
                child: ValueListenableBuilder<String>(
                  valueListenable: PreferencesStore.currency,
                  builder: (_, code, __) => InkWell(
                    borderRadius: BorderRadius.circular(14),
                    onTap: () => _pickCurrency(context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              code,
                              style: AppTheme.body(14, weight: FontWeight.w700),
                            ),
                          ),
                          Icon(
                            Icons.chevron_right,
                            size: 20,
                            color: AppTheme.resolveColor(AppColors.textFaint),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),

              _ChoiceCard(
                title: 'User type',
                icon: Icons.school_outlined,
                tint: AppTheme.resolveColor(AppColors.terracottaTint),
                options: _roles,
                notifier: PreferencesStore.role,
                // Preset categories change with the type; the user's own stay.
                onPicked: syncCategoriesForRole,
              ),
              const SizedBox(height: 14),
              _ChoiceCard(
                title: 'Budgeting style',
                icon: Icons.pie_chart_outline,
                tint: AppTheme.resolveColor(AppColors.goldTint),
                options: _styles,
                notifier: PreferencesStore.budgetStyle,
              ),
              const SizedBox(height: 14),
              // _ChoiceCard(
              //   title: 'Language',
              //   icon: Icons.language,
              //   tint: AppTheme.resolveColor(AppColors.coralTint),
              //   options: _languages,
              //   notifier: PreferencesStore.language,
              // ),
              const SizedBox(height: 14),
              _ChoiceCard(
                title: 'Theme',
                icon: Icons.brightness_6_outlined,
                tint: AppTheme.resolveColor(AppColors.sageTint),
                options: _themes,
                notifier: PreferencesStore.theme,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Card extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color tint;
  final Widget child;
  const _Card({
    required this.title,
    required this.icon,
    required this.tint,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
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
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  icon,
                  size: 20,
                  color: AppTheme.resolveColor(AppColors.text),
                ),
              ),
              const SizedBox(width: 14),
              Text(title, style: AppTheme.body(13.5, weight: FontWeight.w700)),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color tint;
  final List<String> options;
  final ValueNotifier<String> notifier;
  final Future<void> Function(String)? onPicked;
  const _ChoiceCard({
    required this.title,
    required this.icon,
    required this.tint,
    required this.options,
    required this.notifier,
    this.onPicked,
  });

  @override
  Widget build(BuildContext context) {
    return _Card(
      title: title,
      icon: icon,
      tint: tint,
      child: ValueListenableBuilder<String>(
        valueListenable: notifier,
        builder: (_, selected, __) => Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in options)
              GestureDetector(
                onTap: () {
                  final changed = o != notifier.value;
                  notifier.value = o;
                  PreferencesStore.save();
                  if (changed) onPicked?.call(o);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: o == selected
                        ? AppTheme.resolveColor(AppColors.terracotta)
                        : AppTheme.resolveColor(AppColors.background),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: o == selected
                          ? AppTheme.resolveColor(AppColors.terracotta)
                          : AppTheme.resolveColor(AppColors.border),
                    ),
                  ),
                  child: Text(
                    o,
                    style: AppTheme.body(
                      12,
                      weight: FontWeight.w700,
                      color: o == selected
                          ? Colors.white
                          : AppTheme.resolveColor(AppColors.text),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}