import 'dart:async';

import 'package:flutter/material.dart';
import '../models/payment_method.dart';
import '../models/transaction_item.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/payment_method_picker.dart';
import '../widgets/primary_button.dart';
import '../widgets/split_sheet.dart';
import '../services/category_helper.dart';
import '../services/category_store.dart';
import '../services/currency_data.dart';
import '../services/payment_repository.dart';
import '../services/transaction_repository.dart';
import '../services/receipt_scanner.dart';
import '../utils/money_input_formatter.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Full-entry form
class AddTransactionScreen extends StatefulWidget {
  /// check possible duplicates
  final List<TransactionItem> existing;

  final ReceiptData? prefill;

  const AddTransactionScreen(
      {super.key, this.existing = const [], this.prefill});

  @override
  State<AddTransactionScreen> createState() => _AddTransactionScreenState();
}

class _AddTransactionScreenState extends State<AddTransactionScreen> {
  TxType _type = TxType.expense;
  final _amountCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _categoryByUser = false;
  Timer? _aiDebounce;
  DateTime _date = DateTime.now();
  String? _category;
  PaymentMethod? _method = PaymentRepository.instance.defaultMethod;
  bool _split = false;
  final List<SplitLine> _splits = [];

  @override
  void initState() {
    super.initState();
    final r = widget.prefill;
    if (r == null) return;
    if (r.total != null) _amountCtrl.text = _fmtAmt(r.total!);
    if (r.merchant != null) _notesCtrl.text = r.merchant!;
    if (r.date != null) _date = r.date!;
    if (r.merchant != null) _suggestFromNote();
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _aiDebounce?.cancel();
    _notesCtrl.dispose();
    super.dispose();
  }

  bool get _isToday {
    final n = DateTime.now();
    return _date.year == n.year && _date.month == n.month && _date.day == n.day;
  }

  String get _dateLabel =>
      '${_isToday ? 'Today, ' : ''}${_date.day} ${_months[_date.month - 1]}'
      '${_isToday ? '' : ' ${_date.year}'}';

  double get _splitTotal => _splits.fold(0, (s, e) => s + e.amount);
  bool get _amountLocked => _split && _splits.isNotEmpty;

  String _fmtAmt(double v) =>
      v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(2);

  void _snack(String msg) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));

  /// Keeps the main amount equal to the sum of the splits.
  void _syncAmount() {
    _amountCtrl.text = _splits.isEmpty ? '' : _fmtAmt(_splitTotal);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 2),
    );
    if (picked != null) {
      final now = DateTime.now();
      setState(
        () => _date = DateTime(
          picked.year,
          picked.month,
          picked.day,
          now.hour,
          now.minute,
        ),
      );
    }
  }

  Future<String?> _pickFromList(
    String title,
    List<String> options, {
    bool emoji = false,
  }) {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.resolveColor(AppColors.paper),
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (_) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: AppTheme.heading(18)),
              const SizedBox(height: 8),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final o in options)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: emoji
                            ? Text(
                                CategoryStore.instance.emojiFor(o),
                                style: const TextStyle(fontSize: 20),
                              )
                            : null,
                        title: Text(
                          o,
                          style: AppTheme.body(14, weight: FontWeight.w600),
                        ),
                        onTap: () => Navigator.pop(context, o),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openSplitSheet({int? index}) async {
    final result = await showSplitSheet(
      context,
      initial: index == null ? null : _splits[index],
    );
    if (result == null) return;
    setState(() {
      if (index == null) {
        _splits.add(result);
      } else {
        _splits[index] = result;
      }
      _syncAmount();
    });
  }

  void _removeSplit(int i) {
    setState(() {
      _splits.removeAt(i);
      _syncAmount();
    });
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  /// check duplicate transaction
  bool _isDuplicate(TransactionItem a, TransactionItem b) =>
      _sameDay(a.date, b.date) &&
      a.type == b.type &&
      (a.amount - b.amount).abs() < 0.005;

  Future<void> _suggestFromNote() async {
    final text = _notesCtrl.text.trim();
    if (text.isEmpty || _category != null) return;

    final r = await suggestFromText(text);
    if (!mounted) return;

    if (r == null) return;

    final newType = r['type'] == 'income' ? TxType.income : TxType.expense;
    final cats = CategoryStore.instance.names(newType == TxType.expense);
    final cat = r['category'] as String?;
    final amt = r['amount'];
    final title = (r['title'] as String?)?.trim() ?? '';

    setState(() {
      _type = newType;
      if (cat != null && cats.contains(cat)) _category = cat;
      if (amt != null && _amountCtrl.text.trim().isEmpty && !_amountLocked) {
        _amountCtrl.text = _fmtAmt((amt as num).toDouble());
        if (title.isNotEmpty) _notesCtrl.text = title;
      }
    });
  }

  Future<void> _save() async {
    final total = double.tryParse(_amountCtrl.text.trim());
    if (total == null || total <= 0) {
      _snack('Enter an amount');
      return;
    }
    if (_category == null) {
      _snack('Select a category');
      return;
    }
    if (_method == null) {
      _snack('Select a payment method');
      return;
    }

    final note = _notesCtrl.text.trim();
    final ids = TransactionRepository.instance
        .nextIds(_split && _splits.isNotEmpty ? _splits.length : 1);
    final items = <TransactionItem>[];

    if (_split && _splits.isNotEmpty) {
      for (int i = 0; i < _splits.length; i++) {
        items.add(
          TransactionItem(
            id: ids[i],
            splitGroupId: ids.first,
            splitTitle: note.isEmpty ? _category! : note,
            title: _splits[i].label,
            category: _category!,
            amount: _splits[i].amount,
            type: _type,
            date: _date,
            paymentMethod: _method!.title,
            paymentMethodId: _method!.id,
            receiptPath: widget.prefill?.imagePath,
          ),
        );
      }
    } else {
      items.add(
        TransactionItem(
          id: ids.first,
          title: note.isEmpty ? _category! : note,
          category: _category!,
          amount: total,
          type: _type,
          date: _date,
          paymentMethod: _method!.title,
          paymentMethodId: _method!.id,
          receiptPath: widget.prefill?.imagePath,
        ),
      );
    }

    final saved = widget.existing.isNotEmpty
        ? widget.existing
        : TransactionRepository.instance.items;

    final clashingNew = <TransactionItem>[];
    final clashingOld = <TransactionItem>[];
    for (final n in items) {
      final matches = saved.where((e) => _isDuplicate(e, n)).toList();
      if (matches.isEmpty) continue;
      clashingNew.add(n);
      for (final m in matches) {
        if (!clashingOld.any((o) => o.id == m.id)) clashingOld.add(m);
      }
    }

    if (clashingNew.isNotEmpty) {
      final proceed = await showDuplicateDialog(
        context,
        existing: clashingOld,
        incoming: clashingNew,
      );
      if (!mounted) return;
      if (proceed != true) {
        Navigator.pop(context); // discard this entry
        return;
      }
    }

    // Teach the AI model the category the user chose for this note.
    if (note.isNotEmpty && _categoryByUser) {
      rememberCategory(note, _category!, income: _type == TxType.income);
    }

    Navigator.pop(context, items);
  }

  @override
  Widget build(BuildContext context) {
    final isExpense = _type == TxType.expense;
    final categories = CategoryStore.instance.names(isExpense);

    return Scaffold(
      backgroundColor: AppTheme.resolveColor(AppColors.background),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: AppTheme.resolveColor(AppColors.paper),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
                        ),
                        child: Icon(
                          Icons.chevron_left,
                          size: 20,
                          color: AppTheme.resolveColor(AppColors.text),
                        ),
                      ),
                    ),
                  ),
                  Text('Add transaction', style: AppTheme.heading(18)),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _typePill(
                          'Expense',
                          AppTheme.resolveColor(AppColors.coral),
                          isExpense,
                          () => _setType(TxType.expense),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _typePill(
                          'Income',
                          AppTheme.resolveColor(AppColors.sage),
                          !isExpense,
                          () => _setType(TxType.income),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  _FieldBox(
                    label: 'AMOUNT',
                    child: TextField(
                      controller: _amountCtrl,
                      readOnly: _amountLocked,
                      textAlign: TextAlign.right,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [moneyFormatter],
                      style: AppTheme.body(
                        14,
                        weight: FontWeight.w700,
                        color: AppTheme.resolveColor(AppColors.text),
                      ),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        prefixText: '${Money.symbol} ',
                        prefixStyle: AppTheme.body(
                          14,
                          weight: FontWeight.w700,
                          color: AppTheme.resolveColor(AppColors.textMuted),
                        ),
                        hintText: '0',
                        hintStyle: AppTheme.body(
                          14,
                          weight: FontWeight.w700,
                          color: AppTheme.resolveColor(AppColors.textFaint),
                        ),
                      ),
                    ),
                  ),
                  _FieldBox(
                    label: 'DATE',
                    onTap: _pickDate,
                    child: _value(_dateLabel, filled: true),
                  ),
                  _FieldBox(
                    label: 'CATEGORY',
                    onTap: () async {
                      final c = await _pickFromList(
                        'Category',
                        categories,
                        emoji: true,
                      );
                      if (c != null) {
                        setState(() {
                          _category = c;
                          _categoryByUser = true;
                        });
                      }
                    },
                    child: _value(
                      _category ?? 'Select category',
                      filled: _category != null,
                    ),
                  ),
                  _FieldBox(
                    label: 'PAYMENT METHOD',
                    onTap: () async {
                      final p = await showPaymentMethodPicker(
                        context,
                        selectedId: _method?.id,
                      );
                      if (p != null) setState(() => _method = p);
                    },
                    child: _value(
                      _method?.title ?? 'Select method',
                      filled: _method != null,
                    ),
                  ),
                  _FieldBox(
                    label: 'NOTES',
                    stacked: true,
                    child: TextField(
                      controller: _notesCtrl,
                      onChanged: (_) {
                        _aiDebounce?.cancel();
                        _aiDebounce = Timer(
                          const Duration(milliseconds: 700),
                          _suggestFromNote,
                        );
                      },
                      minLines: 1,
                      maxLines: 3,
                      style: AppTheme.body(14, weight: FontWeight.w600),
                      decoration: InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.only(top: 6),
                        hintText: 'Add a note',
                        hintStyle: AppTheme.body(
                          14,
                          weight: FontWeight.w600,
                          color: AppTheme.resolveColor(AppColors.textFaint),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        'Split transaction',
                        style: AppTheme.body(13, weight: FontWeight.w700),
                      ),
                      const Spacer(),
                      Switch(
                        value: _split,
                        activeTrackColor: AppTheme.resolveColor(AppColors.terracotta),
                        activeThumbColor: Colors.white,
                        onChanged: (v) => setState(() => _split = v),
                      ),
                    ],
                  ),
                  if (_split) _splitCard(),
                  const SizedBox(height: 16),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: PrimaryButton(
                label: 'Save transaction',
                color: AppTheme.resolveColor(AppColors.sage),
                onPressed: _save,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _setType(TxType t) => setState(() {
    _type = t;
    _category = null; // category lists differ per type
    _categoryByUser = false;
  });

  Widget _typePill(
    String label,
    Color color,
    bool selected,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected ? color : color.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(21),
        ),
        child: Text(
          label,
          style: AppTheme.body(
            13,
            weight: FontWeight.w700,
            color: Colors.white,
          ),
        ),
      ),
    );
  }

  Widget _value(String text, {required bool filled}) => Text(
    text,
    style: AppTheme.body(
      14,
      weight: FontWeight.w600,
      color: filled ? AppTheme.resolveColor(AppColors.text) : AppTheme.resolveColor(AppColors.textFaint),
    ),
  );

  Widget _splitCard() {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      decoration: BoxDecoration(
        color: AppTheme.resolveColor(AppColors.paper),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
      ),
      child: Column(
        children: [
          for (int i = 0; i < _splits.length; i++) ...[
            Dismissible(
              key: ObjectKey(_splits[i]),
              direction: DismissDirection.endToStart,
              onDismissed: (_) => _removeSplit(i),
              background: Container(
                alignment: Alignment.centerRight,
                child: Icon(Icons.delete_outline, color: AppTheme.resolveColor(AppColors.coral)),
              ),
              child: InkWell(
                onTap: () => _openSplitSheet(index: i), // edit
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: i.isEven
                              ? AppTheme.resolveColor(AppColors.sageTint)
                              : AppTheme.resolveColor(AppColors.coralTint),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _splits[i].icon,
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          _splits[i].label,
                          style: AppTheme.body(13, weight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${Money.symbol} ${_fmtAmt(_splits[i].amount)}',
                        style: AppTheme.body(
                          13,
                          weight: FontWeight.w800,
                          color: AppTheme.resolveColor(AppColors.terracottaDark),
                        ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => _removeSplit(i), // delete
                        child: Icon(
                          Icons.close,
                          size: 16,
                          color: AppTheme.resolveColor(AppColors.textFaint),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Divider(height: 1, color: AppTheme.resolveColor(AppColors.border)),
          ],
          TextButton(
            onPressed: () => _openSplitSheet(), // create
            child: Text(
              '+ Add split',
              style: AppTheme.body(
                11,
                weight: FontWeight.w700,
                color: AppTheme.resolveColor(AppColors.terracottaDark),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FieldBox extends StatelessWidget {
  final String label;
  final Widget child;
  final VoidCallback? onTap;
  final bool stacked;

  const _FieldBox({
    required this.label,
    required this.child,
    this.onTap,
    this.stacked = false,
  });

  @override
  Widget build(BuildContext context) {
    final labelText = Text(
      label,
      style: AppTheme.body(
        10,
        weight: FontWeight.w700,
        color: AppTheme.resolveColor(AppColors.textFaint),
      ),
    );

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            color: AppTheme.resolveColor(AppColors.paper),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
          ),
          child: stacked
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [labelText, child],
                )
              : Row(
                  children: [
                    labelText,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: child,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}


Future<bool?> showDuplicateDialog(
  BuildContext context, {
  required List<TransactionItem> existing,
  required List<TransactionItem> incoming,
}) {
  return showDialog<bool>(
    context: context,
    barrierDismissible: false,
    barrierColor: Colors.black.withValues(alpha: 0.45),
    builder: (_) => _DuplicateDialog(existing: existing, incoming: incoming),
  );
}

class _DuplicateDialog extends StatelessWidget {
  final List<TransactionItem> existing;
  final List<TransactionItem> incoming;

  const _DuplicateDialog({required this.existing, required this.incoming});

  String _time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m ${d.hour < 12 ? 'AM' : 'PM'}';
  }

  String _when(DateTime d) {
    final n = DateTime.now();
    final today = d.year == n.year && d.month == n.month && d.day == n.day;
    final day = today ? 'Today' : '${d.day} ${_months[d.month - 1]}';
    return '$day, ${_time(d)}';
  }

  @override
  Widget build(BuildContext context) {
    final rows = <Widget>[];
    final all = [
      for (final e in existing) (e, false),
      for (final n in incoming) (n, true),
    ];
    for (int i = 0; i < all.length; i++) {
      if (i > 0) {
        rows.add(Divider(height: 1, color: AppTheme.resolveColor(AppColors.border)));
      }
      rows.add(_row(all[i].$1, isNew: all[i].$2));
    }

    return Dialog(
      backgroundColor: AppTheme.resolveColor(AppColors.paper),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 22, 18, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: AppTheme.resolveColor(AppColors.coralTint),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(
                Icons.warning_amber_rounded,
                size: 24,
                color: AppTheme.resolveColor(AppColors.terracottaDark),
              ),
            ),
            const SizedBox(height: 14),
            Text('Duplicate Detected', style: AppTheme.heading(20)),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'Similar transaction with the same date has been detected!',
                textAlign: TextAlign.center,
                style: AppTheme.body(12, color: AppTheme.resolveColor(AppColors.textMuted)),
              ),
            ),
            const SizedBox(height: 18),
            Flexible(
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
                ),
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  child: Column(children: rows),
                ),
              ),
            ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 50,
              child: OutlinedButton(
                onPressed: () => Navigator.pop(context, true),
                style: OutlinedButton.styleFrom(
                  backgroundColor: AppTheme.resolveColor(AppColors.paper),
                  side: BorderSide(color: AppTheme.resolveColor(AppColors.border)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(25),
                  ),
                ),
                child: Text(
                  'Continue Save',
                  style: AppTheme.body(
                    13,
                    weight: FontWeight.w700,
                    color: AppTheme.resolveColor(AppColors.text),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            PrimaryButton(
              label: 'Discard this entry',
              color: AppTheme.resolveColor(AppColors.terracotta),
              onPressed: () => Navigator.pop(context, false),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(TransactionItem t, {required bool isNew}) {
    final isExpense = t.type == TxType.expense;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: isNew ? AppTheme.resolveColor(AppColors.coralTint) : AppTheme.resolveColor(AppColors.sageTint),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              CategoryStore.instance.emojiFor(t.category),
              style: const TextStyle(fontSize: 18),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: t.title,
                        style: AppTheme.body(
                          13,
                          weight: FontWeight.w700,
                          color: AppTheme.resolveColor(AppColors.text),
                        ),
                      ),
                      if (isNew)
                        TextSpan(
                          text: '  (new)',
                          style: AppTheme.body(
                            11,
                            weight: FontWeight.w700,
                            color: AppTheme.resolveColor(AppColors.terracottaDark),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  _when(t.date),
                  style: AppTheme.body(11, color: AppTheme.resolveColor(AppColors.textMuted)),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            '${isExpense ? '-' : '+'} ${Money.format(t.amount)}',
            style: AppTheme.body(
              13,
              weight: FontWeight.w800,
              color: isExpense ? AppTheme.resolveColor(AppColors.terracottaDark) : AppTheme.resolveColor(AppColors.sage),
            ),
          ),
        ],
      ),
    );
  }
}