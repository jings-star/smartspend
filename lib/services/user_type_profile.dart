/// One place that says how each user type is treated.
///
/// The role strings match PreferencesStore.role: 'Student' / 'Working Adult'.
/// Income types and the starter categories already live in OnboardingDefaults,
/// so this file only holds what was missing: the suggested budgeting style,
/// the savings target and the recurring templates.
///
/// Template category names match the ones OnboardingDefaults creates for each
/// user type (e.g. 'Rent', 'Loan Repayment', 'Phone & Data').
library;

class RecurringTemplate {
  final String name;
  final String category;
  final bool isIncome;

  /// Shown under the name. The amount is left empty on purpose: it is personal.
  final String hint;

  const RecurringTemplate(
    this.name,
    this.category, {
    this.isIncome = false,
    this.hint = '',
  });
}

class UserTypeProfile {
  final String role;

  /// Must match a title in budgeting_style_sheet.dart (_styles).
  final String suggestedBudgetStyle;

  /// Share of income to save, e.g. 0.10 = 10%.
  final double savingsTarget;

  /// Short line for the UI, e.g. under the savings goal.
  final String savingsNote;

  final List<RecurringTemplate> recurringTemplates;

  const UserTypeProfile({
    required this.role,
    required this.suggestedBudgetStyle,
    required this.savingsTarget,
    required this.savingsNote,
    required this.recurringTemplates,
  });

  static const student = UserTypeProfile(
    role: 'Student',
    // A fixed allowance fits fixed "envelopes" per category.
    suggestedBudgetStyle: 'Envelope Method',
    savingsTarget: 0.10,
    savingsNote: 'Save about 10% of your allowance the day it arrives.',
    recurringTemplates: [
      RecurringTemplate('Monthly allowance', 'Allowance',
          isIncome: true, hint: 'From family'),
      RecurringTemplate('Scholarship', 'Scholarship',
          isIncome: true, hint: 'If you receive one'),
      RecurringTemplate('Hostel / rent', 'Housing'),
      RecurringTemplate('Phone top-up', 'Phone & Data'),
      RecurringTemplate('Transport pass', 'Transport'),
      RecurringTemplate('Streaming', 'Entertainment'),
    ],
  );

  static const workingAdult = UserTypeProfile(
    role: 'Working Adult',
    suggestedBudgetStyle: '50 / 30 / 20 Rule',
    savingsTarget: 0.20,
    savingsNote: 'Save 20% of income and keep 3–6 months of expenses in reserve.',
    recurringTemplates: [
      RecurringTemplate('Salary', 'Salary', isIncome: true),
      RecurringTemplate('Side income', 'Freelance',
          isIncome: true, hint: 'If you have any'),
      RecurringTemplate('Rent / mortgage', 'Rent'),
      RecurringTemplate('Car / loan repayment', 'Loan Repayment'),
      RecurringTemplate('Utilities', 'Bills & Utilities'),
      RecurringTemplate('Phone & internet', 'Bills & Utilities'),
      RecurringTemplate('Insurance', 'Insurance'),
    ],
  );

  /// Anything that is not 'Working Adult' falls back to Student,
  /// which is also the app's default role.
  static UserTypeProfile of(String role) =>
      role == 'Working Adult' ? workingAdult : student;
}
