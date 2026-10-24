import 'dart:async';

import 'package:flutter/material.dart';

import '../models/onboarding_profile.dart';
import '../services/category_store.dart';
import '../services/onboarding_defaults.dart';
import '../services/onboarding_repository.dart';
import '../services/preferences_store.dart';
import '../services/user_type_profile.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/primary_button.dart';
import '../widgets/slim_progress_bar.dart';

/// First-time screens: 3 intro pages, then 7 short questions.
/// The answers are saved as the user's defaults.
class OnboardingScreen extends StatefulWidget {
  /// Called when the user finishes or skips. If it is null the screen
  /// closes itself with Navigator.pop (when it was pushed as a route).
  final VoidCallback? onFinished;

  const OnboardingScreen({super.key, this.onFinished});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  static const _introCount = 3;
  static const _totalPages = _introCount + 10;

  final _pageController = PageController();
  final _amountController = TextEditingController();

  int _page = 0;
  bool _saving = false;

  // The answers
  String _role = 'Student';
  final Set<String> _incomeTypes = {};
  int _incomeDay = 1;
  String _checkFrequency = '';
  String _leftoverHabit = '';
  String _challenge = '';
  String _goal = '';
  String _currency = 'MYR';
  String _theme = 'Light';
  String _budgetStyle = '';
  bool _styleChosen = false; // true once the user taps a style themselves

  @override
  void initState() {
    super.initState();
    final current = PreferencesStore.role.value;
    _role = OnboardingDefaults.roles.contains(current) ? current : 'Student';
    // Start with the style that suits the user type. They can change it.
    _budgetStyle = UserTypeProfile.of(_role).suggestedBudgetStyle;
  }

  @override
  void dispose() {
    _pageController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  // ---------- navigation ----------

  /// Can the user press Continue on this page?
  bool get _canContinue {
    switch (_page) {
      case 6:
        return _incomeTypes.isNotEmpty;
      case 7: // the amount is optional, but if typed it must be a number > 0
        final text = _amountController.text.trim();
        return text.isEmpty || (double.tryParse(text) ?? 0) > 0;
      case 8:
        return _checkFrequency.isNotEmpty;
      case 9:
        return _leftoverHabit.isNotEmpty;
      case 10:
        return _budgetStyle.isNotEmpty;
      case 11:
        return _challenge.isNotEmpty;
      case 12:
        return _goal.isNotEmpty;
      default:
        return true;
    }
  }

  void _goToPage(int page) {
    FocusScope.of(context).unfocus();
    _pageController.animateToPage(
      page,
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
    );
  }

  void _next() {
    if (_page < _totalPages - 1) {
      _goToPage(_page + 1);
    } else {
      _finish();
    }
  }

  void _back() {
    if (_page > 0) _goToPage(_page - 1);
  }

  // ---------- saving ----------

  Future<void> _finish({bool skipped = false}) async {
    setState(() => _saving = true);
    try {
      final amount = double.tryParse(_amountController.text.trim());

      final profile = skipped
          ? OnboardingProfile(
              completed: true,
              role: _role,
              currency: _currency,
              theme: _theme,
            )
          : OnboardingProfile(
              completed: true,
              role: _role,
              incomeTypes: _incomeTypes.toList(),
              checkFrequency: _checkFrequency,
              leftoverHabit: _leftoverHabit,
              challenge: _challenge,
              goal: _goal,
              monthlyIncome: amount,
              incomeDay: _incomeDay,
              currency: _currency,
              theme: _theme,
              budgetingStyle: _budgetStyle,
            );

      // Do not make the user wait if the internet is slow: the save carries on.
      await OnboardingRepository.instance
          .save(profile)
          .timeout(const Duration(seconds: 8), onTimeout: () {});

      if (!skipped) {
        // The selected role becomes the default shown on the profile.
        PreferencesStore.role.value = profile.role;

        // Apply the chosen currency, theme and budgeting style, then save them
        // (this is what the Preferences page shows).
        PreferencesStore.currency.value = profile.currency;
        PreferencesStore.theme.value = profile.theme;
        if (profile.budgetingStyle.isNotEmpty) {
          PreferencesStore.budgetStyle.value = profile.budgetingStyle;
        }
        unawaited(PreferencesStore.save());

        // Add the categories that match this user (in the background).
        unawaited(() async {
          try {
            // Preset categories for this type (Student / Working Adult) plus
            // the extras from the answers (income types, tuition, rent...).
            await CategoryStore.instance.applyRole(
              profile.role,
              extras: OnboardingDefaults.categoriesFor(profile),
            );
          } catch (e) {
            debugPrint('Could not add categories: $e');
          }
        }());
      }

      if (!mounted) return;
      _close();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save your answers: $e')),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// Leaves the onboarding (inline inside OnboardingGate, or as a route).
  void _close() {
    final done = widget.onFinished;
    if (done != null) {
      done();
    } else {
      Navigator.pop(context);
    }
  }

  // ---------- pages ----------

  void _setRole(String role) {
    setState(() {
      _role = role;
      if (!_styleChosen) {
        _budgetStyle = UserTypeProfile.of(role).suggestedBudgetStyle;
      }
      // Keep only the income choices that exist for this role.
      final valid = OnboardingDefaults.incomeOptionsFor(role);
      _incomeTypes.removeWhere((type) => !valid.contains(type));
    });
  }

  List<Widget> _buildPages() {
    return [
      // ----- intro -----
      const _IntroPage(
        icon: Icons.receipt_long_outlined,
        title: 'Track every ringgit',
        text: 'Log what you spend and earn in seconds, and see where your money goes.',
      ),
      const _IntroPage(
        icon: Icons.auto_awesome,
        title: 'Smart help, made for you',
        text: 'Automatic categories, budget tips and insights that fit how you handle money.',
      ),
      const _IntroPage(
        icon: Icons.savings_outlined,
        title: 'Reach your goals',
        text: 'Set budgets and savings goals. Answer a few quick questions and we will set things up for you.',
      ),

      // ----- 1. role -----
      _QuestionPage(
        title: 'Which best describes you?',
        subtitle: 'We will set up the app to match.',
        children: [
          _ChoiceCard(
            label: 'Student',
            icon: Icons.school_outlined,
            selected: _role == 'Student',
            onTap: () => _setRole('Student'),
          ),
          _ChoiceCard(
            label: 'Working Adult',
            icon: Icons.work_outline,
            selected: _role == 'Working Adult',
            onTap: () => _setRole('Working Adult'),
          ),
        ],
      ),

      // ----- currency -----
      _QuestionPage(
        title: 'Which currency do you use?',
        subtitle: 'You can change it later in settings.',
        children: [
          for (final c in OnboardingDefaults.currencies)
            _ChoiceCard(
              label: '${c.$2}  ·  ${c.$3} (${c.$1})',
              selected: _currency == c.$1,
              onTap: () => setState(() => _currency = c.$1),
            ),
        ],
      ),

      // ----- theme -----
      _QuestionPage(
        title: 'Pick your look',
        subtitle: 'Choose how SmartSpend looks. You can change it later.',
        children: [
          _ChoiceCard(
            label: 'Light',
            icon: Icons.light_mode_outlined,
            selected: _theme == 'Light',
            onTap: () => setState(() => _theme = 'Light'),
          ),
          _ChoiceCard(
            label: 'Dark',
            icon: Icons.dark_mode_outlined,
            selected: _theme == 'Dark',
            onTap: () => setState(() => _theme = 'Dark'),
          ),
          _ChoiceCard(
            label: 'Match my device',
            icon: Icons.brightness_auto_outlined,
            selected: _theme == 'System',
            onTap: () => setState(() => _theme = 'System'),
          ),
        ],
      ),

      // ----- 2. income types -----
      _QuestionPage(
        title: 'How do you get money?',
        subtitle: 'Pick all that apply.',
        children: [
          for (final option in OnboardingDefaults.incomeOptionsFor(_role))
            _ChoiceCard(
              label: option,
              multi: true,
              selected: _incomeTypes.contains(option),
              onTap: () => setState(() {
                if (!_incomeTypes.add(option)) _incomeTypes.remove(option);
              }),
            ),
        ],
      ),

      // ----- 3. amount + day -----
      _QuestionPage(
        title: _role == 'Student'
            ? 'How much allowance do you get each month?'
            : 'How much do you earn each month?',
        subtitle: 'Optional. It helps us suggest a budget. You can change it later.',
        children: [
          TextField(
            controller: _amountController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (_) => setState(() {}),
            style: AppTheme.body(15),
            cursorColor: AppTheme.resolveColor(AppColors.terracotta),
            decoration: _fieldDecoration(
              'Amount in ${OnboardingDefaults.symbolFor(_currency)}, e.g. 800',
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Which day of the month does it arrive?',
            style: AppTheme.body(13, weight: FontWeight.w700),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              color: AppTheme.resolveColor(AppColors.paper),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
            ),
            child: DropdownButton<int>(
              value: _incomeDay,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              dropdownColor: AppTheme.resolveColor(AppColors.paper),
              style: AppTheme.body(14),
              items: [
                for (var day = 1; day <= 31; day++)
                  DropdownMenuItem(value: day, child: Text('Day $day')),
              ],
              onChanged: (day) => setState(() => _incomeDay = day ?? _incomeDay),
            ),
          ),
        ],
      ),

      // ----- 4. how often they check -----
      _singleChoicePage(
        title: 'How often do you check your spending?',
        options: const ['Daily', 'Weekly', 'Rarely'],
        value: _checkFrequency,
        onChanged: (v) => setState(() => _checkFrequency = v),
      ),

      // ----- 5. leftover money -----
      _singleChoicePage(
        title: 'When you have money left over, you usually...',
        options: const ['Save it', 'Spend it', 'It depends'],
        value: _leftoverHabit,
        onChanged: (v) => setState(() => _leftoverHabit = v),
      ),

      // ----- budgeting style (same list as Preferences) -----
      _singleChoicePage(
        title: 'Which budgeting style do you want to use?',
        subtitle: 'We picked one for you. You can change it later in Preferences.',
        options: PreferencesStore.budgetStyles,
        value: _budgetStyle,
        onChanged: (v) => setState(() {
          _budgetStyle = v;
          _styleChosen = true;
        }),
      ),

      // ----- 6. biggest challenge -----
      _singleChoicePage(
        title: 'What is your biggest money challenge?',
        options: const [
          'Overspending',
          'Impulse buying',
          'Not saving enough',
          'Keeping track',
        ],
        value: _challenge,
        onChanged: (v) => setState(() => _challenge = v),
      ),

      // ----- 7. goal -----
      _singleChoicePage(
        title: 'What do you want most from SmartSpend?',
        options: const [
          'Save more',
          'Control spending',
          'Pay off debt',
          'Just track',
        ],
        value: _goal,
        onChanged: (v) => setState(() => _goal = v),
      ),
    ];
  }

  Widget _singleChoicePage({
    required String title,
    String subtitle = 'Choose one.',
    required List<String> options,
    required String value,
    required ValueChanged<String> onChanged,
  }) {
    return _QuestionPage(
      title: title,
      subtitle: subtitle,
      children: [
        for (final option in options)
          _ChoiceCard(
            label: option,
            selected: value == option,
            onTap: () => onChanged(option),
          ),
      ],
    );
  }

  InputDecoration _fieldDecoration(String hint) {
    OutlineInputBorder border(Color color) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color),
        );

    return InputDecoration(
      hintText: hint,
      hintStyle: AppTheme.body(14, color: AppTheme.resolveColor(AppColors.textFaint)),
      filled: true,
      fillColor: AppTheme.resolveColor(AppColors.paper),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: border(AppTheme.resolveColor(AppColors.border)),
      enabledBorder: border(AppTheme.resolveColor(AppColors.border)),
      focusedBorder: border(AppTheme.resolveColor(AppColors.terracotta)),
    );
  }

  // ---------- screen ----------

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _totalPages - 1;

    // The back button of the phone cannot close this screen half-way.
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppTheme.resolveColor(AppColors.background),
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 0),
                child: Row(
                  children: [
                    SizedBox(
                      width: 40,
                      child: _page > 0
                          ? IconButton(
                              onPressed: _saving ? null : _back,
                              icon: const Icon(Icons.chevron_left),
                            )
                          : null,
                    ),
                    Expanded(
                      child: SlimProgressBar(value: (_page + 1) / _totalPages),
                    ),
                    TextButton(
                      onPressed: _saving ? null : () => _finish(skipped: true),
                      child: Text(
                        'Skip',
                        style: AppTheme.body(
                          13,
                          weight: FontWeight.w700,
                          color: AppTheme.resolveColor(AppColors.textMuted),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: PageView(
                  controller: _pageController,
                  physics: const NeverScrollableScrollPhysics(),
                  onPageChanged: (index) => setState(() => _page = index),
                  children: _buildPages(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
                child: PrimaryButton(
                  label: isLast
                      ? 'Finish'
                      : (_page < _introCount ? 'Next' : 'Continue'),
                  loading: _saving,
                  onPressed: _canContinue ? _next : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------

class _IntroPage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _IntroPage({
    required this.icon,
    required this.title,
    required this.text,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              color: AppTheme.resolveColor(AppColors.terracottaTint),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 48, color: AppTheme.resolveColor(AppColors.terracottaDark)),
          ),
          const SizedBox(height: 32),
          Text(
            title,
            textAlign: TextAlign.center,
            style: AppTheme.heading(26),
          ),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTheme.body(14, color: AppTheme.resolveColor(AppColors.textMuted))
                .copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _QuestionPage extends StatelessWidget {
  final String title;
  final String subtitle;
  final List<Widget> children;

  const _QuestionPage({
    required this.title,
    required this.subtitle,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 28, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: AppTheme.heading(24)),
          const SizedBox(height: 8),
          Text(
            subtitle,
            style: AppTheme.body(13, color: AppTheme.resolveColor(AppColors.textMuted)),
          ),
          const SizedBox(height: 22),
          for (final child in children) ...[
            child,
            const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }
}

/// One tappable answer. Round tick = pick one, square tick = pick many.
class _ChoiceCard extends StatelessWidget {
  final String label;
  final IconData? icon;
  final bool selected;
  final bool multi;
  final VoidCallback onTap;

  const _ChoiceCard({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.multi = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        height: 58,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        decoration: BoxDecoration(
          color: selected ? AppTheme.resolveColor(AppColors.sageTint) : AppTheme.resolveColor(AppColors.paper),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: selected ? AppTheme.resolveColor(AppColors.sage) : AppTheme.resolveColor(AppColors.border),
          ),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(icon, size: 20, color: AppTheme.resolveColor(AppColors.terracottaDark)),
              const SizedBox(width: 14),
            ],
            Expanded(
              child: Text(
                label,
                style: AppTheme.body(14, weight: FontWeight.w600),
              ),
            ),
            Container(
              width: 22,
              height: 22,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                shape: multi ? BoxShape.rectangle : BoxShape.circle,
                borderRadius: multi ? BorderRadius.circular(6) : null,
                color: multi && selected ? AppTheme.resolveColor(AppColors.sage) : null,
                border: Border.all(
                  color: selected ? AppTheme.resolveColor(AppColors.sage) : AppTheme.resolveColor(AppColors.textFaint),
                  width: 1.5,
                ),
              ),
              child: selected
                  ? (multi
                      ? const Icon(Icons.check, size: 14, color: Colors.white)
                      : Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: AppTheme.resolveColor(AppColors.sage),
                            shape: BoxShape.circle,
                          ),
                        ))
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}