import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../models/transaction_item.dart';
import 'ai_service.dart';
import 'category_store.dart';
import 'local_category_memory.dart';


Future<Map<String, dynamic>?> suggestFromText(String text) async {
  final uid = FirebaseAuth.instance.currentUser?.uid;

  if (uid == null) {
    final mem = await LocalCategoryMemory.recall(text);
    if (mem != null) {
      final isIncome = mem['type'] == 'income';
      if (CategoryStore.instance.names(!isIncome).contains(mem['category'])) {
        final m = RegExp(r'(?:rm\s*)?(\d+(?:[.,]\d{1,2})?)', caseSensitive: false)
            .firstMatch(text);
        final title = text
            .replaceAll(RegExp(r'(?:rm\s*)?\d+(?:[.,]\d{1,2})?', caseSensitive: false), '')
            .trim();
        return {
          'title': title.isEmpty ? text : title,
          'amount': m == null ? null : double.tryParse(m.group(1)!.replaceAll(',', '.')),
          'category': mem['category'],
          'type': mem['type'],
          'source': 'local-memory',
        };
      }
    }
  }

  try {
    return await categorize(
      text,
      userId: uid,
      expenseCategories: CategoryStore.instance.names(true),
      incomeCategories: CategoryStore.instance.names(false),
    );
  } catch (e) {
    debugPrint('categorize failed: $e');
    return null;
  }
}

/// Returns just the expense category, or null if unknown.
Future<String?> suggestCategory(String title, double? amount) async {
  final text = amount == null ? title : '$title RM$amount';
  final r = await suggestFromText(text);
  final c = r?['category'] as String?;
  if (c != null && CategoryStore.instance.names(true).contains(c)) return c;
  return null; // the model was not confident enough: let the user choose
}


void rememberCategory(String title, String category, {bool income = false}) {
  if (title.trim().isEmpty) return;
  final type = income ? 'income' : 'expense';
  final uid = FirebaseAuth.instance.currentUser?.uid;
  if (uid == null) {
    LocalCategoryMemory.remember(title, category, type: type);
    return;
  }
  learnCategory(uid, title, category, type: type);
}