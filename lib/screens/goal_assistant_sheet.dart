import 'package:flutter/material.dart';

import '../models/savings_goal.dart';
import '../services/gemini_chat.dart';
import '../widgets/ai_chat_sheet.dart';


Future<void> showGoalAssistantSheet(
  BuildContext context,
  List<SavingsGoal> goals,
) {
  return showAiChatSheet(
    context,
    title: 'Savings Assistant',
    greeting: "Hi! I'm your savings assistant. I can look at your savings "
        'goals and answer any other question too. What would you like to '
        'know?',
    hint: 'Ask about your goals...',
    questions: const [
      'How much should I save monthly?',
      'Can I reach this goal earlier?',
      'Which goal should I prioritize?',
      'Can I afford another goal?',
    ],
    systemPrompt: _goalsPrompt(goals),
  );
}

String _goalsPrompt(List<SavingsGoal> goals) {
  final active = goals.where((g) => !g.isCompleted).toList();
  final totalMonthly =
      active.fold<double>(0, (sum, g) => sum + g.monthlyNeeded);

  final lines = goals.isEmpty
      ? '(no savings goals yet)'
      : goals.map((g) {
          final status = g.isCompleted
              ? 'completed'
              : 'target date ${fmtMonthYear(g.targetDate)}, '
                  'remaining ${fmtRm(g.remaining)}, needs about '
                  '${fmtRm(g.monthlyNeeded.ceilToDouble())}/month';
          return '- ${g.name} (${g.category.name}): saved ${fmtRm(g.saved)} '
              'of ${fmtRm(g.target)} (${(g.progress * 100).round()}%), '
              '$status';
        }).join('\n');

  return '${GeminiChat.rules}\n\n'
      "The user's savings goals:\n$lines\n"
      'Total needed per month for all goals in progress: '
      '${fmtRm(totalMonthly.ceilToDouble())}\n'
      "Note: you do not know the user's income or monthly surplus here; if "
      'it matters for the answer, ask for it or say so.';
}