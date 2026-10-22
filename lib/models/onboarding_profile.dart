/// The answers from the first-time questions.
/// They are saved as the user's DEFAULTS (role, income types, habits, goal).
class OnboardingProfile {
  final bool completed;
  final String role; // 'Student' or 'Working Adult'
  final List<String> incomeTypes; // e.g. ['Allowance', 'Part-time job']
  final String checkFrequency; // 'Daily', 'Weekly', 'Rarely'
  final String leftoverHabit; // 'Save it', 'Spend it', 'It depends'
  final String challenge; // 'Overspending', 'Impulse buying', ...
  final String goal; // 'Save more', 'Control spending', ...
  final double? monthlyIncome; // allowance or salary (optional)
  final int? incomeDay; // day of the month the money arrives
  final String currency; // currency code, e.g. 'MYR'
  final String theme; // 'Light', 'Dark' or 'System'
  final String budgetingStyle; // how they budget now

  const OnboardingProfile({
    this.completed = false,
    this.role = 'Student',
    this.incomeTypes = const [],
    this.checkFrequency = '',
    this.leftoverHabit = '',
    this.challenge = '',
    this.goal = '',
    this.monthlyIncome,
    this.incomeDay,
    this.currency = 'MYR',
    this.theme = 'Light',
    this.budgetingStyle = '',
  });

  bool get isStudent => role == 'Student';

  Map<String, dynamic> toMap() {
    return {
      'completed': completed,
      'role': role,
      'incomeTypes': incomeTypes,
      'checkFrequency': checkFrequency,
      'leftoverHabit': leftoverHabit,
      'challenge': challenge,
      'goal': goal,
      'monthlyIncome': monthlyIncome,
      'incomeDay': incomeDay,
      'currency': currency,
      'theme': theme,
      'budgetingStyle': budgetingStyle,
    };
  }

  factory OnboardingProfile.fromMap(Map<String, dynamic> map) {
    return OnboardingProfile(
      completed: map['completed'] as bool? ?? false,
      role: map['role'] as String? ?? 'Student',
      incomeTypes: (map['incomeTypes'] as List?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      checkFrequency: map['checkFrequency'] as String? ?? '',
      leftoverHabit: map['leftoverHabit'] as String? ?? '',
      challenge: map['challenge'] as String? ?? '',
      goal: map['goal'] as String? ?? '',
      monthlyIncome: (map['monthlyIncome'] as num?)?.toDouble(),
      incomeDay: (map['incomeDay'] as num?)?.toInt(),
      currency: map['currency'] as String? ?? 'MYR',
      theme: map['theme'] as String? ?? 'Light',
      budgetingStyle: map['budgetingStyle'] as String? ?? '',
    );
  }
}