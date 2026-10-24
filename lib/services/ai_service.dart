import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'preferences_store.dart';

// Chrome / Windows / iOS simulator: 127.0.0.1
// Android emulator: 10.0.2.2
// Real phone: your PC's IP, e.g. 'http://192.168.1.5:8000'
String get baseUrl => kIsWeb
    ? 'http://127.0.0.1:8000'
    : (defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:8000'
        : 'http://127.0.0.1:8000');

Future<Map<String, dynamic>> categorize(String text, {String? userId}) async {
  final res = await http
      .post(
        Uri.parse('$baseUrl/categorize'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'text': text, 'user_id': userId}),
      )
      .timeout(const Duration(seconds: 10));
  if (res.statusCode != 200) throw Exception(res.body);
  return jsonDecode(res.body) as Map<String, dynamic>;
}

/// Tell the server which category the user chose, so it remembers next time.
/// Failures are ignored: learning must never block saving.
Future<void> learnCategory(
    String userId, String title, String category,
    {String type = 'expense'}) async {
  try {
    await http
        .post(
          Uri.parse('$baseUrl/learn'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'user_id': userId,
            'title': title,
            'category': category,
            'type': type,
          }),
        )
        .timeout(const Duration(seconds: 10));
  } catch (_) {}
}

/// The role is read from PreferencesStore, so chat_screen.dart does not change.
/// The server must read `user_type` for it to have any effect.
Future<String> sendChat(String userId, String message, {String? userType}) async {
  final res = await http
      .post(
        Uri.parse('$baseUrl/chat'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'user_id': userId,
          'message': message,
          'user_type': userType ?? PreferencesStore.role.value,
        }),
      )
      .timeout(const Duration(seconds: 15));
  if (res.statusCode != 200) throw Exception(res.body);
  return jsonDecode(res.body)['reply'] as String;
}

// ---------------------------------------------------------------------------
// Financial profile (POST /profile)
// ---------------------------------------------------------------------------

/// This month's figures. Work them out from the transactions, then pass them in.
class ProfileInput {
  final double monthlyIncome;
  final double monthlyExpenses;

  /// Moved to savings / goals this month.
  final double monthlySavings;

  /// This month's 'Loan Repayment' transactions.
  final double debtPayments;

  /// Money already set aside as an emergency fund.
  /// null = not tracked, so the server shows no emergency-fund metric.
  final double? emergencyFund;

  final Map<String, double> categorySpend;

  /// Number of expense transactions this month. The server will not label
  /// someone (it says "Getting Started") until there are enough of them.
  final int? expenseCount;

  const ProfileInput({
    required this.monthlyIncome,
    required this.monthlyExpenses,
    this.monthlySavings = 0,
    this.debtPayments = 0,
    this.emergencyFund,
    this.categorySpend = const {},
    this.expenseCount,
  });
}

class ProfileMetric {
  final String key, label, status; // status: good | watch | risk | info
  final double value;
  final double? target;

  const ProfileMetric({
    required this.key,
    required this.label,
    required this.value,
    required this.status,
    this.target,
  });

  factory ProfileMetric.fromJson(Map<String, dynamic> j) => ProfileMetric(
        key: j['key'] as String,
        label: j['label'] as String,
        value: (j['value'] as num).toDouble(),
        target: (j['target'] as num?)?.toDouble(),
        status: j['status'] as String,
      );
}

class FinancialProfile {
  final String userType;

  /// The profile type, e.g. "Balanced Saver". Judged by the server per user type.
  final String label;

  /// One sentence that explains the label.
  final String summary;
  final List<ProfileMetric> metrics;
  final List<String> tips;

  const FinancialProfile({
    required this.userType,
    required this.metrics,
    required this.tips,
    this.label = '',
    this.summary = '',
  });

  factory FinancialProfile.fromJson(Map<String, dynamic> j) => FinancialProfile(
        userType: j['user_type'] as String,
        label: (j['label'] as String?) ?? '',
        summary: (j['summary'] as String?) ?? '',
        metrics: [
          for (final m in (j['metrics'] as List))
            ProfileMetric.fromJson(m as Map<String, dynamic>),
        ],
        tips: [for (final t in (j['tips'] as List)) t as String],
      );
}

/// Asks the server to judge this month's numbers for the user's type.
/// Call it again after the role changes in Preferences.
Future<FinancialProfile> fetchFinancialProfile(
  ProfileInput input, {
  String? userType,
}) async {
  final res = await http
      .post(
        Uri.parse('$baseUrl/profile'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'user_type': userType ?? PreferencesStore.role.value,
          'currency': PreferencesStore.currency.value,
          'monthly_income': input.monthlyIncome,
          'monthly_expenses': input.monthlyExpenses,
          'monthly_savings': input.monthlySavings,
          'debt_payments': input.debtPayments,
          if (input.emergencyFund != null) 'emergency_fund': input.emergencyFund,
          'category_spend': input.categorySpend,
          if (input.expenseCount != null) 'expense_count': input.expenseCount,
        }),
      )
      .timeout(const Duration(seconds: 10));
  if (res.statusCode != 200) throw Exception(res.body);
  return FinancialProfile.fromJson(jsonDecode(res.body) as Map<String, dynamic>);
}
