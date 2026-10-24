import '../models/onboarding_profile.dart';
import '../models/transaction_item.dart';
import '../models/tx_category.dart';
import 'preferences_store.dart';

class _Preset {
  final String name;
  final String emoji;
  final List<String> keywords;

  const _Preset(this.name, this.emoji, this.keywords);
}

/// What changes for each user type. This is only the STARTING point:
/// the user can rename or delete everything later.
class OnboardingDefaults {
  static const roles = ['Student', 'Working Adult'];

  /// Currency choices: (code, symbol, name).
  static const currencies = <(String, String, String)>[
    ('MYR', 'RM', 'Malaysian Ringgit'),
    ('SGD', 'S\$', 'Singapore Dollar'),
    ('USD', '\$', 'US Dollar'),
    ('IDR', 'Rp', 'Indonesian Rupiah'),
    ('THB', '฿', 'Thai Baht'),
    ('EUR', '€', 'Euro'),
  ];

  static String symbolFor(String code) {
    for (final c in currencies) {
      if (c.$1 == code) return c.$2;
    }
    return code;
  }

  static const themes = ['Light', 'Dark', 'System'];

  /// Budgeting style choices. Same list as the Preferences page, so what the
  /// user picks in onboarding shows up there.
  static List<String> get budgetingStyles => PreferencesStore.budgetStyles;

  /// "How do you get money?" choices.
  static List<String> incomeOptionsFor(String role) {
    return role == 'Student'
        ? const ['Allowance', 'Part-time job', 'Scholarship', 'Study loan', 'Freelance']
        : const ['Salary', 'Bonus', 'Freelance', 'Business', 'Investment'];
  }

  /// Categories to add for this user's answers. Names that already exist
  /// are skipped by CategoryRepository.addMissing().
  static List<TxCategory> categoriesFor(OnboardingProfile profile) {
    final base = DateTime.now().microsecondsSinceEpoch;
    var counter = 0;

    TxCategory make(_Preset preset, TxType type) {
      return TxCategory(
        id: '${base + counter++}',
        name: preset.name,
        type: type,
        emoji: preset.emoji,
        keywords: preset.keywords,
      );
    }

    final result = <TxCategory>[];

    // Income categories = the ways of getting money the user picked.
    for (final income in profile.incomeTypes) {
      final preset =
          _incomePresets[income] ?? _Preset(income, '💵', [income.toLowerCase()]);
      result.add(make(preset, TxType.income));
    }

    // Expense categories that match the user type.
    final expenses = profile.isStudent ? _studentExpenses : _adultExpenses;
    for (final preset in expenses) {
      result.add(make(preset, TxType.expense));
    }

    // A student who wants to pay off debt also gets a loan category.
    if (profile.isStudent && profile.goal == 'Pay off debt') {
      result.add(make(_loanPreset, TxType.expense));
    }

    return result;
  }

  static const _incomePresets = <String, _Preset>{
    'Allowance': _Preset('Allowance', '🎒', ['allowance', 'pocket money']),
    'Part-time job': _Preset('Part-time job', '🧑‍🍳', ['part time', 'wage', 'shift']),
    'Scholarship': _Preset('Scholarship', '🏅', ['scholarship', 'bursary', 'stipend']),
    'Study loan': _Preset('Study loan', '🎓', ['ptptn', 'study loan']),
    'Freelance': _Preset('Freelance', '💻', ['freelance', 'commission', 'gig']),
    'Salary': _Preset('Salary', '💰', ['salary', 'payroll']),
    'Bonus': _Preset('Bonus', '🎉', ['bonus', 'incentive']),
    'Business': _Preset('Business', '🏪', ['business', 'sales', 'client']),
    'Investment': _Preset('Investment', '📈', ['dividend', 'interest', 'stock']),
  };

  static const _studentExpenses = <_Preset>[
    _Preset('Tuition & Fees', '🎓', ['tuition', 'semester', 'university', 'college']),
    _Preset('Books & Supplies', '📚', ['book', 'stationery', 'supplies', 'printing']),
    _Preset('Phone & Data', '📱', ['top up', 'topup', 'data plan', 'prepaid']),
  ];

  static const _adultExpenses = <_Preset>[
    _Preset('Rent', '🏠', ['rent', 'landlord', 'mortgage']),
    _Preset('Insurance', '🛡️', ['insurance', 'takaful', 'premium']),
    _Preset('Loan Repayment', '🏦', ['loan', 'instalment', 'installment', 'ptptn']),
    _Preset('Tax', '🧮', ['tax', 'lhdn', 'zakat']),
    _Preset('Family Support', '👨‍👩‍👧', ['parents', 'family', 'support']),
  ];

  static const _loanPreset =
      _Preset('Loan Repayment', '🏦', ['loan', 'instalment', 'ptptn']);
}