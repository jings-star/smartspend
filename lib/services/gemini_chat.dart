import 'dart:convert';

import 'package:http/http.dart' as http;

import 'budget_assistant_service.dart' show ChatTurn;

class GeminiNotConfigured implements Exception {
  @override
  String toString() => 'GEMINI_API_KEY is not set';
}

/// Thrown when the free quota is used up (HTTP 429).
class GeminiQuotaException implements Exception {
  @override
  String toString() => 'Gemini free quota reached';
}


class GeminiChat {
  static const _apiKey = String.fromEnvironment('GEMINI_API_KEY');
  static const _model = String.fromEnvironment('GEMINI_MODEL',
      defaultValue: 'gemini-flash-lite-latest');
  static const _endpoint =
      'https://generativelanguage.googleapis.com/v1beta/models';

  static bool get isConfigured => _apiKey.isNotEmpty;

  static const rules = 'You are the AI assistant inside SmartSpend, a personal '
      'finance app for students and young adults in Malaysia. You can answer '
      'ANY question the user asks, on any topic, using your general '
      'knowledge. Reply in the same language the user writes in. When the '
      "question is about the user's own money or goals, use the data below "
      'and never invent their numbers; if a figure is not in the data, say '
      'so. If a message is short or vague (for example "any other?"), '
      'continue the topic of the previous messages. Be friendly and concise '
      '(under 150 words unless the user asks for more). Use plain text with '
      'short lines and no markdown. Do not add disclaimers or reminders '
      'about not being a financial advisor.';


  static Future<String> ask(String system, List<ChatTurn> history) async {
    if (!isConfigured) throw GeminiNotConfigured();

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
                {'text': system}
              ],
            },
            'contents': contents,
            'generationConfig': {'maxOutputTokens': 900},
          }),
        )
        .timeout(const Duration(seconds: 60));

    if (res.statusCode == 429) throw GeminiQuotaException();
    if (res.statusCode != 200) {
      throw Exception('Gemini ${res.statusCode}: ${res.body}');
    }

    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final candidates = (data['candidates'] as List?) ?? const [];
    final parts = candidates.isEmpty
        ? const []
        : ((candidates.first['content']?['parts'] as List?) ?? const []);
    final text =
        parts.map((p) => (p['text'] as String?) ?? '').join('\n').trim();
    return text.isEmpty ? "Sorry, I couldn't come up with an answer." : text;
  }
}