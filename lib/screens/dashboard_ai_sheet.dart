import 'package:flutter/material.dart';

import '../models/savings_goal.dart';
import '../services/gemini_chat.dart';
import '../widgets/ai_chat_sheet.dart';
import '../widgets/dashboard_data.dart';


Future<void> showDashboardAssistantSheet(
  BuildContext context, {
  required PeriodStats stats,
  required DateTime month,
  required List<SavingsGoal> goals,
}) {
  return showAiChatSheet(
    context,
    title: 'Finance Assistant',
    greeting: "Hi! I'm your finance assistant. I can look at this month's "
        'income, spending and your savings goals, and answer any other '
        'question too. What would you like to know?',
    hint: 'Ask me anything...',
    questions: const [
      'How am I doing this month?',
      'Why did I overspend?',
      'Give me saving tips.',
      'Which goal should I prioritize?',
    ],
    systemPrompt: _dashboardPrompt(stats, month, goals),
  );
}

String _dashboardPrompt(
    PeriodStats s, DateTime month, List<SavingsGoal> goals) {
  final cats = s.categories.isEmpty
      ? '(no expenses yet)'
      : s.categories
          .take(10)
          .map((c) => '- ${c.key}: ${fmtMoney(c.value)}')
          .join('\n');

  final change = s.expenseChangePct;
  final trend = (change == null || s.prevExpense == null)
      ? 'No earlier month to compare with.'
      : 'Expenses are ${change >= 0 ? 'up' : 'down'} ${change.abs().round()}% '
          "from last month's ${fmtMoney(s.prevExpense!)}.";

  final goalLines = goals.isEmpty
      ? '(no savings goals yet)'
      : goals.map((g) {
          final status = g.isCompleted
              ? 'completed'
              : 'target ${fmtMonthYear(g.targetDate)}, needs about '
                  '${fmtRm(g.monthlyNeeded.ceilToDouble())}/month';
          return '- ${g.name}: saved ${fmtRm(g.saved)} of ${fmtRm(g.target)} '
              '(${(g.progress * 100).round()}%), $status';
        }).join('\n');

  return '${GeminiChat.rules}\n\n'
      'Month shown on the dashboard: ${monthYear(month)}\n'
      'Income: ${fmtMoney(s.income)}\n'
      'Expenses: ${fmtMoney(s.expense)}\n'
      'Balance left: ${fmtMoney(s.balance)} '
      '(${(s.savedPct * 100).round()}% of income saved)\n'
      'Financial Health Score: ${s.healthScore}/100 (${s.healthLabel})\n'
      '$trend\n'
      'Spending by category (biggest first):\n$cats\n\n'
      'Savings goals:\n$goalLines';
}