import 'package:flutter/material.dart';
import '../services/category_store.dart';
import '../services/transaction_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/category_form_sheet.dart';
import '../widgets/confirm_delete_dialog.dart';
import '../widgets/round_back_button.dart';

class CategoryScreen extends StatefulWidget {
  const CategoryScreen({super.key});

  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  bool isExpense = true;

  final _store = CategoryStore.instance;

  List<CategoryDef> get categories => _store.list(isExpense);

  int _count(String name) => TransactionRepository.instance.items
      .where((t) => t.category == name)
      .length;

  void _toast(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: AppTheme.body(13, color: Colors.white)),
      ),
    );
  }

  Future<void> showCategoryDialog({CategoryDef? category}) async {
    final result = await showCategoryFormSheet(
      context,
      initialName: category?.name,
      initialEmoji: category == null ? null : _store.emojiFor(category.name),
      isDuplicate: (name) => categories.any(
        (item) =>
            item != category && item.name.toLowerCase() == name.toLowerCase(),
      ),
    );

    if (!mounted || result == null) return;

    if (category == null) {
      _store.add(isExpense, result.name, result.emoji);
    } else {
      _store.update(category, result.name, result.emoji);
    }
    setState(() {});

    _toast(category == null ? 'Category added' : 'Category updated');
  }

  Future<void> deleteCategory(CategoryDef category) async {
    final confirm = await showConfirmDeleteDialog(
      context,
      title: 'Delete this category?',
      message: 'Are you sure you want to delete "${category.name}"?\n'
          "This can't be undone.",
    );

    if (confirm && mounted) {
      _store.remove(isExpense, category);
      setState(() {});
      _toast('Category deleted');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.resolveColor(AppColors.background),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: SizedBox(
                height: 40,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: RoundBackButton(),
                    ),
                    Text('Categories', style: AppTheme.heading(17)),
                    Align(
                      alignment: Alignment.centerRight,
                      child: GestureDetector(
                        onTap: () => showCategoryDialog(),
                        child: Padding(
                          padding: const EdgeInsets.all(6),
                          child: Text(
                            '+ Add',
                            style: AppTheme.body(
                              13,
                              weight: FontWeight.w700,
                              color: AppTheme.resolveColor(AppColors.terracottaDark),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Expense / Income switch
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                height: 38,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  color: Colors.white70,
                  border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Row(
                  children: [
                    _tabButton(
                      label: 'Expense',
                      selected: isExpense,
                      onTap: () {
                        setState(() => isExpense = true);
                      },
                    ),
                    _tabButton(
                      label: 'Income',
                      selected: !isExpense,
                      onTap: () {
                        setState(() => isExpense = false);
                      },
                    ),
                  ],
                ),
              ),
            ),

            const SizedBox(height: 10),

            // Category list
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFFDFA),
                      border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
                      borderRadius: BorderRadius.circular(19),
                    ),
                    child: categories.isEmpty
                        ? const Padding(
                            padding: EdgeInsets.all(28),
                            child: Center(child: Text('No categories yet.')),
                          )
                        : Column(
                            children: categories.map((category) {
                              return _categoryRow(category);
                            }).toList(),
                          ),
                  ),
                ],
              ),
            )
          ],
        ),
      ),
    );
  }

  Widget _tabButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? AppTheme.resolveColor(AppColors.terracotta) : Colors.transparent,
            borderRadius: BorderRadius.circular(22),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? Colors.white : AppTheme.resolveColor(AppColors.terracotta),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _categoryRow(CategoryDef category) {
    final count = _count(category.name);
    return Container(
      height: 64,
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: AppTheme.resolveColor(AppColors.border), width: 0.8)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: const Color(0xFFF0E4D0),
              borderRadius: BorderRadius.circular(11),
            ),
            alignment: Alignment.center,
            child: Text(_store.emojiFor(category.name),
                style: const TextStyle(fontSize: 20)),
          ),
          const SizedBox(width: 10),

          Expanded(
            child: InkWell(
              onTap: () => showCategoryDialog(category: category),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 2),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      category.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: AppTheme.resolveColor(AppColors.text),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '$count ${count == 1 ? 'transaction' : 'transactions'}',
                      style: const TextStyle(
                        color: Color(0xFF978778),
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          IconButton(
            onPressed: () => deleteCategory(category),
            icon: const Icon(
              Icons.delete_outline,
              color: Color(0xFFD45F49),
              size: 19,
            ),
            tooltip: 'Delete category',
          ),
        ],
      ),
    );
  }

  Widget _navItem(IconData icon, String label) {
    final selected = label == 'Account';

    return InkWell(
      onTap: () {
      },
      child: SizedBox(
        width: 65,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 21,
              color: selected ? AppTheme.resolveColor(AppColors.terracotta) : const Color(0xFFB3A58F),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                fontSize: 10,
                color: selected
                    ? AppTheme.resolveColor(AppColors.terracotta)
                    : const Color(0xFF9C8E7B),
              ),
            ),
          ],
        ),
      ),
    );
  }
}