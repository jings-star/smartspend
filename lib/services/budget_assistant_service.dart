import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/budget.dart';
import '../models/recurring_transaction.dart' show currencySymbol, formatMoney;
import 'budget_store.dart';
import 'budget_style_service.dart';

class ChatTurn {
  final bool fromUser;
  final String text;

  /// Error messages are shown in the chat but never sent back to the API.
  final bool isError;

  const ChatTurn({
    required this.fromUser,
    required this.text,
    this.isError = false,
  });
}


class BudgetAssistantService {
  static const _apiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const _model =
      String.fromEnvironment('GEMINI_MODEL', defaultValue: 'gemini-flash-lite-latest');
  static const _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models';

  bool get isConfigured => _apiKey.isNotEmpty;

  Future<String> ask(List<ChatTurn> history, List<Budget> budgets) async {
    final question = history.last.text;
    if (!isConfigured) return _offlineReply(question, budgets);


    final contents = <Map<String, dynamic>>[];
    for (final t in history) {
      if (t.isError) continue;
      final role = t.fromUser ? 'user' : 'model';
      if (contents.isEmpty && role != 'user') continue;
      contents.add({
        'role': role,
        'parts': [
          {'text': t.text}
        ],
      });
    }

    final res = await http
        .post(
          Uri.parse('$_endpoint/$_model:generateContent'),
          headers: {
            'content-type': 'application/json',
            'x-goog-api-key': _apiKey,
          },
          body: jsonEncode({
            'system_instruction': {
              'parts': [
                {'text': _systemPrompt(budgets)}
              ],
            },
            'contents': contents,
            'generationConfig': {'maxOutputTokens': 900},
          }),
        )
        .timeout(const Duration(seconds: 60));

    if (res.statusCode == 429) return _offlineReply(question, budgets);
    if (res.statusCode != 200) {
      throw Exception('Gemini ${res.statusCode}: ${res.body}');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final candidates = (data['candidates'] as List?) ?? const [];
    final parts = candidates.isEmpty
        ? const []
        : ((candidates.first['content']?['parts'] as List?) ?? const []);
    final text = parts
        .map((p) => (p['text'] as String?) ?? '')
        .join('\n')
        .trim();
    return text.isEmpty ? "Sorry, I couldn't come up with an answer." : text;
  }

  String _systemPrompt(List<Budget> budgets) {
    final s = currencySymbol();
    final store = BudgetStore.instance;
    final lines = budgets.map((b) {
      final alloc = store.weekAllocation(b);
      final week = alloc == null
          ? ''
          : '; week ${BudgetStore.weekIndexOf(DateTime.now()) + 1} of the '
              'month: allocated $s ${formatMoney(alloc)}, '
              'spent $s ${formatMoney(store.weekSpent(b))}';
      return '- ${b.category}: limit $s ${formatMoney(b.amount)} '
          '${b.period.label.toLowerCase()}, spent $s ${formatMoney(b.spent)} '
          '(${b.percent}%)$week';
    }).join('\n');

    return 'You are the AI assistant inside SmartSpend, a personal '
        'finance app for students and young adults in Malaysia. You can '
        'answer ANY question the user asks, on any topic, using your '
        'general knowledge. Reply in the same language the user writes in. '
        "When the question is about the user's own money or budgets, use the "
        'budget data below and never invent their numbers; if a figure is '
        'not in the data, say so. If a message is short or vague (for '
        'example "any other?"), continue the topic of the previous '
        'messages. The budgeting styles in the app are: 50/30/20 Rule, '
        'Zero-Based Budgeting, Pay Yourself First and Envelope Method. '
        'Be friendly and concise (under 150 words unless the user asks for '
        'more). Use plain text with short lines and no markdown. When '
        'giving money suggestions, use amounts in $s. Do not add '
        'disclaimers or reminders about not being a financial advisor.\n\n'
        "The user's budgets:\n${lines.isEmpty ? '(none yet)' : lines}\n\n"
        '${BudgetStyleService.summaryForAssistant()}\n'
        'When giving budgeting advice, prefer the terms of this style unless '
        'the user asks about other approaches.';
  }

  // ---------- offline fallback ----------

  String _offlineReply(String question, List<Budget> budgets) {
    if (budgets.isEmpty) {
      return 'You have no budgets yet. Tap + on the Budgets page to add one, '
          'and I can start giving suggestions.';
    }

    final s = currencySymbol();
    String money(double v) => '$s ${formatMoney(v)}';

    final over = budgets.where((b) => b.status == BudgetStatus.over).toList()
      ..sort((a, b) => b.progress.compareTo(a.progress));
    final near = budgets.where((b) => b.status == BudgetStatus.warning).toList()
      ..sort((a, b) => b.progress.compareTo(a.progress));
    final safe = budgets.where((b) => b.status == BudgetStatus.safe).toList()
      ..sort((a, b) =>
          (b.amount - b.spent).compareTo(a.amount - a.spent));

    final q = question.toLowerCase();

    if (q.contains('overspend')) {
      if (over.isEmpty && near.isEmpty) {
        return 'Good news: every budget is still under 90% of its limit.';
      }
      final lines = <String>[
        for (final b in over)
          '${b.category} is over its limit at ${b.percent}% '
              '(${money(b.spent)} of ${money(b.amount)}).',
        for (final b in near)
          '${b.category} is close to its limit at ${b.percent}%.',
      ];
      return lines.join('\n');
    }

    if (q.contains('cut')) {
      final targets = [...over, ...near];
      if (targets.isEmpty) {
        final top = [...budgets]..sort((a, b) => b.spent.compareTo(a.spent));
        return 'Nothing is close to its limit right now. If you want to save '
            'more, ${top.first.category} is where you spend the most '
            '(${money(top.first.spent)}), so start there.';
      }
      return 'Start by easing off here:\n'
          '${targets.map((b) => '- ${b.category} (${b.percent}% used)').join('\n')}\n'
          'Even a small cut in these will keep you inside your limits.';
    }

    // Recommendation / reallocation (the default answer).
    if (over.isEmpty) {
      if (near.isNotEmpty) {
        return '${near.first.category} is at ${near.first.percent}%, so keep '
            'an eye on it. Everything else looks healthy. '
            "Nothing needs to move yet.";
      }
      return "You're within every limit. Nice! If you want to save more, "
          'move a little from your least-used budget to savings next month.';
    }

    final worst = over.first;
    final overshoot = worst.spent - worst.amount;
    if (safe.isEmpty) {
      return '${worst.category} is ${money(overshoot)} over its limit and no '
          'other budget has much room. Consider raising the total budget or '
          'trimming spending there.';
    }
    final donor = safe.first;
    final room = donor.amount - donor.spent;
    final move = (room * 0.5 < overshoot ? room * 0.5 : overshoot);
    return '${worst.category} is ${money(overshoot)} over its limit.\n'
        '${donor.category} has ${money(room)} unused '
        '(only ${donor.percent}% spent).\n'
        'Next month, try moving about ${money(move)} from ${donor.category} '
        'to ${worst.category}.';
  }
}