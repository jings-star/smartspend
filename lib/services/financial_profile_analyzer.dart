import '../models/onboarding_profile.dart';

/// The result of "AI Financial Profile Analysis".
class FinancialProfile {
  final String label; // shown as the gold tag, e.g. "Balanced Saver"
  final String summary;
  final List<String> tips;

  const FinancialProfile({
    required this.label,
    required this.summary,
    required this.tips,
  });
}

/// The result of "AI Smart Budget Recommendation".
class BudgetSuggestion {
  final String method; // e.g. "50 / 30 / 20"
  final int needsPercent;
  final int wantsPercent;
  final int savingsPercent;
  final double? needs; // RM amounts (null when the income is unknown)
  final double? wants;
  final double? savings;
  final double? dailyLimit; // RM per day for needs + wants
  final String note;

  const BudgetSuggestion({
    required this.method,
    required this.needsPercent,
    required this.wantsPercent,
    required this.savingsPercent,
    required this.needs,
    required this.wants,
    required this.savings,
    required this.dailyLimit,
    required this.note,
  });
}

/// Works out a financial profile and a budget from the onboarding answers.
///
/// It uses simple rules for now (no internet, instant, free). Both functions
/// take the same input and give the same output shape an AI would, so you can
/// later swap the inside for a real AI call (for example the Claude API,
/// called from a Cloud Function so the key stays secret) without changing the
/// screens.
class FinancialProfileAnalyzer {
  // ----------------------------------------------------------------
  // Financial profile
  // ----------------------------------------------------------------

  static FinancialProfile analyze(OnboardingProfile p) {
    var score = 0;
    score += const {'Daily': 2, 'Weekly': 1}[p.checkFrequency] ?? 0;
    score += const {'Save it': 2, 'It depends': 1}[p.leftoverHabit] ?? 0;
    if (p.challenge == 'Impulse buying' || p.challenge == 'Overspending') {
      score -= 1;
    }

    final String label;
    final String summary;
    if (score >= 4) {
      label = 'Careful Planner';
      summary = 'You check your money often and keep what is left over.';
    } else if (score >= 2) {
      label = 'Balanced Saver';
      summary = 'You have good habits, and a little more routine would help.';
    } else {
      label = 'Spontaneous Spender';
      summary = 'You enjoy spending, so clear limits will help you the most.';
    }

    return FinancialProfile(
      label: label,
      summary: summary,
      tips: _tips(p),
    );
  }

  static List<String> _tips(OnboardingProfile p) {
    final tips = <String>[];

    switch (p.challenge) {
      case 'Overspending':
        tips.add('Set a weekly limit for your wants and watch the budget bar.');
      case 'Impulse buying':
        tips.add('Wait 24 hours before buying anything that is not on your list.');
      case 'Not saving enough':
        tips.add('Move your savings out as soon as money arrives.');
      case 'Keeping track':
        tips.add('Log each purchase on the same day. Small habits add up.');
    }

    tips.add(
      p.isStudent
          ? 'Divide your allowance by the days until the next one to get a daily limit.'
          : 'Try to keep fixed bills under about half of your income.',
    );

    if (p.goal == 'Pay off debt') {
      tips.add('Pay more than the minimum on your loan whenever you can.');
    } else if (p.goal == 'Save more') {
      tips.add('Set a savings goal with a date, so it feels real.');
    }

    return tips.take(3).toList();
  }

  // ----------------------------------------------------------------
  // Budget recommendation
  // ----------------------------------------------------------------

  static BudgetSuggestion recommendBudget(OnboardingProfile p) {
    var needs = p.isStudent ? 60 : 50;
    var wants = 30;
    var savings = p.isStudent ? 10 : 20;
    var note = p.isStudent
        ? 'Students usually have fixed costs like food, transport and fees, so more goes to needs.'
        : 'A common rule of thumb: 50% needs, 30% wants, 20% savings.';

    switch (p.goal) {
      case 'Save more':
        wants -= 5;
        savings += 5;
        note = '$note We moved 5% from wants to savings to match your goal.';
      case 'Pay off debt':
        wants -= 10;
        savings += 10;
        note = '$note We moved 10% from wants to savings and debt repayment.';
    }

    final income = p.monthlyIncome;
    final hasIncome = income != null && income > 0;

    double? amount(int percent) => hasIncome ? income * percent / 100 : null;

    final now = DateTime.now();
    final daysInMonth = DateTime(now.year, now.month + 1, 0).day;
    final dailyLimit =
        hasIncome ? income * (needs + wants) / 100 / daysInMonth : null;

    return BudgetSuggestion(
      method: '$needs / $wants / $savings',
      needsPercent: needs,
      wantsPercent: wants,
      savingsPercent: savings,
      needs: amount(needs),
      wants: amount(wants),
      savings: amount(savings),
      dailyLimit: dailyLimit,
      note: '$note This is a guide, not financial advice.',
    );
  }
}
