import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';


class LocalCategoryMemory {
  static const String _key = 'smartspend_guest_category_memory_v1';
  static const int _maxEntries = 500;


  static String keyFor(String text) {
    final noAmount = text.replaceAll(
      RegExp(r'(?:rm\s*)?\d+(?:[.,]\d{1,2})?', caseSensitive: false),
      ' ',
    );
    return noAmount
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9 ]'), '')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
  }

  static Future<Map<String, dynamic>> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw == null) return {};
      return Map<String, dynamic>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  static Future<Map<String, String>?> recall(String text) async {
    final key = keyFor(text);
    if (key.isEmpty) return null;
    final e = (await _load())[key];
    if (e is! Map) return null;
    final c = e['category'];
    if (c is! String || c.isEmpty) return null;
    return {'category': c, 'type': (e['type'] as String?) ?? 'expense'};
  }

  static Future<void> remember(String text, String category,
      {String type = 'expense'}) async {
    final key = keyFor(text);
    if (key.isEmpty || category.trim().isEmpty) return;
    try {
      final all = await _load();
      all.remove(key); // re-insert so the newest is last
      all[key] = {'category': category.trim(), 'type': type};
      while (all.length > _maxEntries) {
        all.remove(all.keys.first); // drop the oldest
      }
      final p = await SharedPreferences.getInstance();
      await p.setString(_key, jsonEncode(all));
    } catch (_) {
      // learning must never block saving
    }
  }
}
