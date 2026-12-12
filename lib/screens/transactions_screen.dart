import 'package:flutter/material.dart';
import '../models/app_notification.dart';
import '../models/transaction_item.dart';
import '../models/tx_filter.dart';
import '../services/transaction_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/add_transaction_sheet.dart';
import 'filter_sheet.dart';
import 'add_transaction_screen.dart';
import 'edit_transaction_screen.dart';
import 'transaction_details_screen.dart';
import 'summary_card.dart';
import 'transaction_group_card.dart';
import 'quick_add_screen.dart';
import 'scan_receipt_flow.dart';
import 'notifications_screen.dart';
// import 'app_shell.dart';
import '../services/category_store.dart';
import '../services/preferences_store.dart';
import '../widgets/tax_relief_prompt.dart';

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});

  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  // All data comes from the repository:
  //   guest  -> memory,   logged in -> Firestore (only that user's data).
  final TransactionRepository _repo = TransactionRepository.instance;

  // Start on the current month (a new user has no data, so it must not be
  // an old month).
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  TxFilter _filter = const TxFilter();

  // Search is separate from the filter sheet.
  final TextEditingController _search = TextEditingController();
  bool _searching = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _toggleSearch() {
    setState(() {
      _searching = !_searching;
      if (!_searching) _search.clear();
    });
  }

  /// True when the text matches the note, category, payment method,
  /// amount, or any line of a split transaction.
  bool _matchesQuery(TransactionItem t, String q) {
    bool one(TransactionItem x) =>
        x.title.toLowerCase().contains(q) ||
        x.category.toLowerCase().contains(q) ||
        x.paymentMethod.toLowerCase().contains(q) ||
        x.amount.toStringAsFixed(2).contains(q);
    if (one(t)) return true;
    if ((t.splitTitle ?? '').toLowerCase().contains(q)) return true;
    return t.isSplit && t.splitParts.any(one);
  }

  String get _monthLabel => '${_monthNames[_month.month - 1]} ${_month.year}';

  void _shiftMonth(int delta) =>
      setState(() => _month = DateTime(_month.year, _month.month + delta));

  List<TransactionItem> get _visible {
    // Each split transaction is shown as ONE item; its lines are shown on the
    // details screen.
    final all = groupSplitLines(_repo.items);
    final q = _search.text.trim().toLowerCase();
    // While a filter is on or the user is typing a search, look through ALL
    // months (not only the month shown at the top).
    final inMonth = (_filter.isActive || q.isNotEmpty)
        ? all
        : all
              .where(
                (t) =>
                    t.date.year == _month.year && t.date.month == _month.month,
              )
              .toList();
    final filtered = _filter.apply(inMonth);
    if (q.isEmpty) return filtered;
    return filtered.where((t) => _matchesQuery(t, q)).toList();
  }

  /// Every transaction of the month shown at the top. The Income / Expense /
  /// Balance cards use this, so a filter or a search never changes them.
  List<TransactionItem> get _monthItems => groupSplitLines(_repo.items)
      .where(
        (t) => t.date.year == _month.year && t.date.month == _month.month,
      )
      .toList();

  /// Saves in the background and shows a message if it fails.
  void _save(Future<void> Function() action) {
    action().catchError((Object error) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not save: $error')));
    });
  }

  Future<void> _onAdd() async {
    final mode = await showAddTransactionSheet(context);
    if (mode == null || !mounted) return;
    if (mode == AddMode.full) {
      final added = await Navigator.push<List<TransactionItem>>(
        context,
        MaterialPageRoute(
          builder: (_) => AddTransactionScreen(existing: _repo.items),
        ),
      );
      _addItems(added);
    } else if (mode == AddMode.scan) {
      final added = await startReceiptScan(context, existing: _repo.items);
      _addItems(added);
    } else {
      final added = await Navigator.push<List<TransactionItem>>(
        context,
        MaterialPageRoute(builder: (_) => const QuickAddScreen()),
      );
      _addItems(added);
    }
  }

  void _addItems(List<TransactionItem>? added) {
    if (added == null || added.isEmpty) return;
    setState(
      () => _month = DateTime(added.first.date.year, added.first.date.month),
    );
    _save(() => _repo.addAll(added));
    offerTaxRelief(context, added);
  }

  Future<void> _openDetails(TransactionItem t) async {
    final action = await Navigator.push<TransactionDetailAction>(
      context,
      MaterialPageRoute(builder: (_) => TransactionDetailsScreen(item: t)),
    );
    if (action == null || !mounted) return;
    switch (action) {
      case TransactionDetailAction.edit:
        await _openEdit(t);
        break;
      case TransactionDetailAction.delete:
        final ids = t.isSplit ? [for (final p in t.splitParts) p.id] : [t.id];
        _save(() => _repo.deleteMany(ids));
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('Transaction deleted')));
        break;
    }
  }

  Future<void> _openEdit(TransactionItem t) async {
    final r = await Navigator.push<EditTransactionResult>(
      context,
      MaterialPageRoute(
        builder: (_) => EditTransactionScreen(
          type: t.type,
          amount: t.amount,
          date: t.date,
          category: t.category,
          paymentMethod: t.paymentMethod,
          paymentMethodId: t.paymentMethodId,
          notes: t.title, // Notes field maps to title
          splits: [
            for (final p in t.splitParts)
              SplitLine(
                label: p.title == t.title ? '' : p.title,
                amount: p.amount,
              ),
          ],
        ),
      ),
    );
    if (r == null || !mounted) return;

    final title = r.notes.isEmpty ? r.category : r.notes;
    // Every saved line of this transaction (a split has several).
    final oldIds = t.isSplit ? [for (final p in t.splitParts) p.id] : [t.id];
    // Reuse the old ids first; only extra lines get new numbers.
    final ids = [...oldIds.take(r.splits.length)];
    if (ids.length < r.splits.length) {
      ids.addAll(_repo.nextIds(r.splits.length - ids.length));
    }
    final replacements = r.splits.isEmpty
        ? [
            TransactionItem(
              id: oldIds.first,
              title: title,
              category: r.category,
              amount: r.amount,
              type: r.type,
              date: r.date,
              paymentMethod: r.paymentMethod,
              paymentMethodId: r.paymentMethodId,
              receiptPath: t.receiptPath,
            ),
          ]
        : [
            for (var i = 0; i < r.splits.length; i++)
              TransactionItem(
                id: ids[i],
                splitGroupId: ids.first,
                splitTitle: title,
                title: r.splits[i].label.isEmpty ? title : r.splits[i].label,
                category: r.category,
                amount: r.splits[i].amount,
                type: r.type,
                date: r.date,
                paymentMethod: r.paymentMethod,
                paymentMethodId: r.paymentMethodId,
                receiptPath: t.receiptPath,
              ),
          ];

    setState(() => _month = DateTime(r.date.year, r.date.month));
    _save(() => _repo.replaceMany(oldIds, replacements));
  }

  Future<void> _openFilter() async {
    final result = await showFilterSheet(
      context,
      initial: _filter,
      all: _repo.items,
    );
    if (result != null) setState(() => _filter = result);
  }

  @override
  Widget build(BuildContext context) {
    // Redraw whenever the data OR the selected currency changes.
    return ListenableBuilder(
      listenable: Listenable.merge([
        _repo,
        PreferencesStore.currency,
        CategoryStore.instance,
        _search,
      ]),
      builder: (context, _) => _buildPage(context),
    );
  }

  Widget _buildPage(BuildContext context) {
    final items = _visible; // the list: filter / search result
    final monthItems = _monthItems; // the cards: always the whole month
    final income = monthItems
        .where((t) => t.type == TxType.income)
        .fold<double>(0, (s, t) => s + t.amount);
    final expense = monthItems
        .where((t) => t.type == TxType.expense)
        .fold<double>(0, (s, t) => s + t.amount);

    // group by week (Monday start), keep sort order of first appearance
    final weeks = <DateTime, List<TransactionItem>>{};
    for (final t in items) {
      final d = DateTime(t.date.year, t.date.month, t.date.day);
      final monday = d.subtract(Duration(days: d.weekday - 1));
      weeks.putIfAbsent(monday, () => []).add(t);
    }

    return Scaffold(
      backgroundColor: AppTheme.resolveColor(AppColors.background),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
              child: Row(
                children: [
                  Text(
                    _monthLabel,
                    style: AppTheme.heading(17, color: AppTheme.resolveColor(AppColors.text)),
                  ),
                  const Spacer(),
                  // Search: type to find transactions.
                  _roundIcon(
                    _searching ? Icons.close : Icons.search,
                    _toggleSearch,
                    active: _searching,
                  ),
                  const SizedBox(width: 8),
                  // Filter: opens the filter sheet (separate from search).
                  _roundIcon(
                    Icons.filter_list_rounded,
                    _openFilter,
                    active: _filter.isActive,
                  ),
                  const SizedBox(width: 8),
                  // Red dot on the bell while there is an unread notification.
                  ListenableBuilder(
                    listenable: NotificationStore.instance,
                    builder: (context, _) => _roundIcon(
                      NotificationStore.instance.unreadCount > 0
                          ? Icons.notifications
                          : Icons.notifications_none,
                      () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const NotificationsScreen(),
                        ),
                      ),
                      badge: NotificationStore.instance.unreadCount > 0,
                    ),
                  ),
                ],
              ),
            ),
            if (_searching) ...[
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _SearchField(controller: _search),
              ),
            ],
            const SizedBox(height: 14),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    onPressed: () => _shiftMonth(-1),
                    icon: Icon(
                      Icons.chevron_left,
                      color: AppTheme.resolveColor(AppColors.textMuted),
                    ),
                  ),
                  Text(
                    _monthLabel,
                    style: AppTheme.heading(20, color: AppTheme.resolveColor(AppColors.text)),
                  ),
                  IconButton(
                    onPressed: () => _shiftMonth(1),
                    icon: Icon(
                      Icons.chevron_right,
                      color: AppTheme.resolveColor(AppColors.textMuted),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Expanded(
                    child: SummaryCard(
                      label: 'Income',
                      amount: income,
                      dotColor: AppTheme.resolveColor(AppColors.sage),
                      amountColor: AppTheme.resolveColor(AppColors.text),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SummaryCard(
                      label: 'Expense',
                      amount: expense,
                      dotColor: AppTheme.resolveColor(AppColors.terracottaDark),
                      amountColor: AppTheme.resolveColor(AppColors.terracottaDark),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SummaryCard(
                      label: 'Balance',
                      amount: income - expense,
                      dotColor: AppTheme.resolveColor(AppColors.gold),
                      amountColor: AppTheme.resolveColor(AppColors.gold),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: items.isEmpty
                  ? Center(
                      child: Text(
                        'No transactions found',
                        style: TextStyle(color: AppTheme.resolveColor(AppColors.textMuted)),
                      ),
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                      children: [
                        for (final e in weeks.entries)
                          TransactionWeekCard(
                            weekStart: e.key,
                            items: e.value,
                            onTap: (t) => _openDetails(t),
                          ),
                      ],
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        backgroundColor: AppTheme.resolveColor(AppColors.terracotta),
        foregroundColor: Colors.white,
        shape: const CircleBorder(),
        onPressed: _onAdd,
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }

  Widget _roundIcon(
    IconData icon,
    VoidCallback onTap, {
    bool filled = false,
    bool active = false,
    bool badge = false, // small red dot (unread notifications)
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: filled ? AppTheme.resolveColor(AppColors.terracotta) : AppTheme.resolveColor(AppColors.paper),
              shape: BoxShape.circle,
              border: Border.all(
                color: active ? AppTheme.resolveColor(AppColors.terracotta) : AppTheme.resolveColor(AppColors.border),
              ),
            ),
            child: Icon(
              icon,
              size: 16,
              color: filled
                  ? Colors.white
                  : (active ? AppTheme.resolveColor(AppColors.terracotta) : AppTheme.resolveColor(AppColors.textMuted)),
            ),
          ),
          if (badge)
            Positioned(
              top: 0,
              right: 0,
              child: Container(
                width: 11,
                height: 11,
                decoration: BoxDecoration(
                  color: const Color(0xFFE53935),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppTheme.resolveColor(AppColors.background),
                    width: 1.5,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  const _SearchField({required this.controller});

  OutlineInputBorder _b(Color c) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c),
      );

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      autofocus: true,
      cursorColor: AppTheme.resolveColor(AppColors.terracotta),
      style: AppTheme.body(13),
      decoration: InputDecoration(
        hintText: 'Search transactions...',
        hintStyle:
            AppTheme.body(13, color: AppTheme.resolveColor(AppColors.textFaint)),
        filled: true,
        fillColor: AppTheme.resolveColor(AppColors.paper),
        prefixIcon: Icon(Icons.search,
            size: 18, color: AppTheme.resolveColor(AppColors.terracottaDark)),
        contentPadding: const EdgeInsets.symmetric(vertical: 14),
        border: _b(AppTheme.resolveColor(AppColors.border)),
        enabledBorder: _b(AppTheme.resolveColor(AppColors.border)),
        focusedBorder: _b(AppTheme.resolveColor(AppColors.terracotta)),
      ),
    );
  }
}