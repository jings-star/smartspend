import 'package:flutter/material.dart';

/// One category (name + icon). Used by the Category page AND every
/// screen that lets the user pick a category.
class CategoryDef {
  String name;
  IconData icon;
  CategoryDef(this.name, this.icon);
}

/// The single shared list of categories.
/// Category page edits it; Add / Quick add / Edit / Filter only read it.
///
/// NOTE: this lives in memory only, so custom categories are lost when the
/// app restarts. Persist to Firestore (users/{uid}/categories) to keep them.
class CategoryStore extends ChangeNotifier {
  CategoryStore._();
  static final CategoryStore instance = CategoryStore._();

  // Names match what the rest of the app (and the AI server) already uses.
  final List<CategoryDef> _expense = [
    CategoryDef('Food', Icons.lunch_dining),
    CategoryDef('Shopping', Icons.shopping_bag),
    CategoryDef('Transport', Icons.directions_bus),
    CategoryDef('Bills', Icons.receipt_long),
    CategoryDef('Personal Care', Icons.spa_outlined),
    CategoryDef('Entertainment', Icons.movie),
    CategoryDef('Health', Icons.medication_outlined),
    CategoryDef('Education', Icons.school_outlined),
    CategoryDef('Groceries', Icons.local_grocery_store_outlined),
  ];

  final List<CategoryDef> _income = [
    CategoryDef('Salary', Icons.work),
    CategoryDef('Allowance', Icons.account_balance_wallet),
    CategoryDef('Gift', Icons.card_giftcard),
    CategoryDef('Other', Icons.more_horiz),
  ];

  List<CategoryDef> _list(bool expense) => expense ? _expense : _income;

  /// Full objects (for the Category page).
  List<CategoryDef> list(bool expense) => List.unmodifiable(_list(expense));

  /// Just the names (for pickers and filters).
  List<String> names(bool expense) =>
      _list(expense).map((c) => c.name).toList();

  /// Every name, expense + income.
  List<String> get allNames => [...names(true), ...names(false)];

  IconData iconFor(String name) {
    for (final c in [..._expense, ..._income]) {
      if (c.name == name) return c.icon;
    }
    return Icons.sell_outlined;
  }

  void add(bool expense, String name, IconData icon) {
    _list(expense).add(CategoryDef(name, icon));
    notifyListeners();
  }

  void update(CategoryDef c, String name, IconData icon) {
    c.name = name;
    c.icon = icon;
    notifyListeners();
  }

  void remove(bool expense, CategoryDef c) {
    _list(expense).remove(c);
    notifyListeners();
  }
}
