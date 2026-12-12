import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import 'preferences_store.dart';


String get baseUrl {
  if (kIsWeb) return 'http://127.0.0.1:8000';
  if (defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:8000';
  }
  return 'http://127.0.0.1:8000';
}


Future<Map<String, dynamic>> categorize(
  String text, {
  String? userId,
  List<String>? expenseCategories,
  List<String>? incomeCategories,
}) async {
  final res = await http
      .post(
        Uri.parse('$baseUrl/categorize'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'text': text,
          'user_id': userId,
          if (expenseCategories != null) 'expense_categories': expenseCategories,
          if (incomeCategories != null) 'income_categories': incomeCategories,
        }),
      )
      .timeout(const Duration(seconds: 10));
  if (res.statusCode != 200) throw Exception(res.body);
  return jsonDecode(res.body) as Map<String, dynamic>;
}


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
      .timeout(const Duration(seconds: 30));
  if (res.statusCode != 200) throw Exception(res.body);
  return jsonDecode(res.body)['reply'] as String;
}

// ---------------------------------------------------------------------------
// Financial profile (POST /profile)
// ---------------------------------------------------------------------------

class ProfileInput {
  final double monthlyIncome;
  final double monthlyExpenses;

  final double monthlySavings;

  final double debtPayments;


  final double? emergencyFund;

  final Map<String, double> categorySpend;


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
  final String key, label, status;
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

  final String label;

  final String summary;
  final List<ProfileMetric> metrics;
  final List<String> tips;

  final List<String> budgetTips;


  final String? recommendedStyle;
  final String styleReason;

  const FinancialProfile({
    required this.userType,
    required this.metrics,
    required this.tips,
    this.budgetTips = const [],
    this.recommendedStyle,
    this.styleReason = '',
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
        budgetTips: [
          for (final t in ((j['budget_tips'] as List?) ?? const [])) t as String,
        ],
        recommendedStyle: j['recommended_style'] as String?,
        styleReason: (j['style_reason'] as String?) ?? '',
      );
}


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