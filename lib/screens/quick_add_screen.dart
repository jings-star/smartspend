import 'dart:async';
import 'package:flutter/material.dart';
import '../models/payment_method.dart';
import '../models/transaction_item.dart';
import '../services/category_helper.dart';
import '../services/category_store.dart';
import '../services/payment_repository.dart';
import '../services/transaction_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/payment_method_picker.dart';
import '../widgets/primary_button.dart';
import '../services/currency_data.dart';
import 'add_transaction_screen.dart' show showDuplicateDialog;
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

class _Parsed {
  final String merchant;
  final double? amount;
  final String? error;
  const _Parsed(this.merchant, this.amount, [this.error]);
}


_Parsed _parse(String input) {
  final text = input.trim();
  if (text.isEmpty) return const _Parsed('', null);

  final matches = RegExp(r'(\d+(?:\.\d{1,2})?)').allMatches(text).toList();
  double? amount;
  var rest = text;
  if (matches.isNotEmpty) {
    final m = matches.last;
    amount = double.tryParse(m.group(1)!);
    rest = (text.substring(0, m.start) + text.substring(m.end))
        .replaceAll(RegExp(r'\brm\b', caseSensitive: false), '')
        .trim();
  }
  final merchant = rest
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty)
      .map((w) => w[0].toUpperCase() + w.substring(1).toLowerCase())
      .join(' ');


  String? error;
  if (RegExp(r'(?:^|[\s(])[-\u2212\u2013]\s*\d|\brm\s*[-\u2212\u2013]\s*\d',
          caseSensitive: false)
      .hasMatch(text)) {
    error = 'Negative amounts are not allowed';
  } else if (RegExp(r'\d,\d').hasMatch(text)) {
    error = 'No commas in the amount. Type 1000, not 1,000';
  } else if (RegExp(r'\d+\.\d*\.\d').hasMatch(text)) {
    error = 'Only one decimal point is allowed';
  } else if (RegExp(r'\d+\.\d{3,}').hasMatch(text)) {
    error = 'Maximum 2 decimal places';
  }

  return _Parsed(merchant, error == null ? amount : null, error);
}


class QuickAddScreen extends StatefulWidget {
  final List<TransactionItem> existing;

  const QuickAddScreen({super.key, this.existing = const []});

  @override
  State<QuickAddScreen> createState() => _QuickAddScreenState();
}

class _QuickAddScreenState extends State<QuickAddScreen> {
  final _ctrl = TextEditingController();
  TxType _type = TxType.expense;
  DateTime _when = DateTime.now();
  PaymentMethod? _method = PaymentRepository.instance.defaultMethod;

  _Parsed _parsed = const _Parsed('', null);
  String? _merchantOv;
  double? _amountOv;
  String? _categoryOv;

  Timer? _debounce;
  String? _serverCat;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  String get _merchant => _merchantOv ?? _parsed.merchant;
  double? get _amount => _amountOv ?? _parsed.amount;
  String get _fallback => 'Other';

  String? get _category {
    if (_categoryOv != null) return _categoryOv;
    final cats = CategoryStore.instance.names(_type == TxType.expense);
    if (_serverCat != null && cats.contains(_serverCat)) return _serverCat;
    if (_merchant.isEmpty) return null;
    return _fallback;
  }

  bool get _canSave => _merchant.isNotEmpty && _amount != null && _amount! > 0;

  bool get _isToday {
    final n = DateTime.now();
    return _when.year == n.year && _when.month == n.month && _when.day == n.day;
  }

  String get _whenLabel {
    final h = _when.hour % 12 == 0 ? 12 : _when.hour % 12;
    final m = _when.minute.toString().padLeft(2, '0');
    final ap = _when.hour >= 12 ? 'PM' : 'AM';
    final day = _isToday ? 'Today' : '${_when.day} ${_months[_when.month - 1]}';
    return '$day, $h:$m $ap';
  }

  void _onChanged(String v) {
    setState(() {
      _parsed = _parse(v);
      _merchantOv = null;
      _amountOv = null;
      _categoryOv = null;
      _serverCat = null;
    });
    _debounce?.cancel();
    if (_parsed.error != null) showMoneyError(_parsed.error!);
    if (v.trim().isEmpty || _parsed.error != null) return;
    _debounce = Timer(const Duration(milliseconds: 600), () => _askServer(v));
  }

  Future<void> _askServer(String text) async {
    final r = await suggestFromText(text);
    if (r == null || !mounted || _ctrl.text != text)
      return;
    final cat = r['category'] as String?;
    if (cat == null) return;

    final newType = r['type'] == 'income' ? TxType.income : TxType.expense;
    final cats = CategoryStore.instance.names(newType == TxType.expense);
    if (!cats.contains(cat)) return;

    setState(() {
      _type = newType;
      _serverCat = cat;
    });
  }

  Future<void> _pickWhen() async {
    final d = await showDatePicker(
      context: context,
      initialDate: _when,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 2),
    );
    if (d == null || !mounted) return;
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_when),
    );
    if (!mounted) return;
    setState(
      () => _when = DateTime(
        d.year,
        d.month,
        d.day,
        t?.hour ?? _when.hour,
        t?.minute ?? _when.minute,
      ),
    );
  }

  Future<String?> _pickFromList(String title, List<String> options,
      {bool categories = false}) {
    return showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.resolveColor(AppColors.paper),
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
                        leading: categories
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

  Future<String?> _editText(
    String title,
    String initial, {
    bool number = false,
  }) async {
    final c = TextEditingController(text: initial);
    final r = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.resolveColor(AppColors.paper),
        title: Text(title, style: AppTheme.heading(18)),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: number
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          inputFormatters: number ? [moneyFormatter] : null,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            prefixText: number ? '${Money.symbol} ' : null,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final text = c.text.trim();
              if (number) {
                final n = double.tryParse(text);
                if (n == null || n <= 0) {
                  showMoneyError('Enter an amount above 0');
                  return;
                }
              }
              Navigator.pop(ctx, text);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    );
    c.dispose();
    return r;
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  bool _isDuplicate(TransactionItem a, TransactionItem b) =>
      _sameDay(a.date, b.date) &&
      a.type == b.type &&
      (a.amount - b.amount).abs() < 0.005;

  Future<void> _save() async {
    final category = _category ?? _fallback;
    if (category == _fallback) {
      CategoryStore.instance
          .ensureCategory(_type == TxType.expense, _fallback, '📦');
    }

    final item = TransactionItem(
      id: TransactionRepository.instance.nextIds(1).first,
      title: _merchant,
      category: category,
      amount: _amount!,
      type: _type,
      date: _when,
      paymentMethod: _method?.title ?? '',
      paymentMethodId: _method?.id,
    );


    final saved = widget.existing.isNotEmpty
        ? widget.existing
        : TransactionRepository.instance.items;
    debugPrint('QuickAdd duplicate check: ${saved.length} saved, '
        'new = ${item.type} ${item.amount} ${item.date}');
    final clashes = saved.where((e) => _isDuplicate(e, item)).toList();
    if (clashes.isNotEmpty) {
      final proceed = await showDuplicateDialog(
        context,
        existing: clashes,
        incoming: [item],
      );
      if (!mounted) return;
      if (proceed != true) {
        Navigator.pop(context); // discard this entry
        return;
      }
    }


    if (_categoryOv != null) {
      rememberCategory(_merchant, category, income: _type == TxType.income);
    }

    Navigator.pop(context, [item]);
  }

  @override
  Widget build(BuildContext context) {
    final isExpense = _type == TxType.expense;
    final cats = CategoryStore.instance.names(isExpense);
    final amt = _amount;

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
                  Text('Quick add', style: AppTheme.heading(18)),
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
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                    decoration: BoxDecoration(
                      color: AppTheme.resolveColor(AppColors.paper),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: AppTheme.resolveColor(AppColors.terracotta),
                        width: 1.2,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'TYPE HERE',
                          style: AppTheme.body(
                            10,
                            weight: FontWeight.w700,
                            color: AppTheme.resolveColor(AppColors.textFaint),
                          ),
                        ),
                        TextField(
                          controller: _ctrl,
                          autofocus: true,
                          onChanged: _onChanged,
                          textInputAction: TextInputAction.done,
                          style: AppTheme.heading(
                            15,
                          ).copyWith(fontWeight: FontWeight.w500),
                          decoration: InputDecoration(
                            isDense: true,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.only(top: 6),
                            hintText: 'e.g. village grocer 17.35',
                            hintStyle: AppTheme.heading(15).copyWith(
                              fontWeight: FontWeight.w500,
                              color: AppTheme.resolveColor(AppColors.textFaint),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppTheme.resolveColor(AppColors.paper),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
                    ),
                    child: Column(
                      children: [
                        _row(
                          'Merchant',
                          _merchant.isEmpty ? '—' : _merchant,
                          onTap: () async {
                            final v = await _editText('Merchant', _merchant);
                            if (v != null && v.isNotEmpty) {
                              setState(() => _merchantOv = v);
                            }
                          },
                        ),
                        Divider(height: 1, color: AppTheme.resolveColor(AppColors.border)),
                        _row(
                          'Amount',
                          amt == null ? '—' : Money.format(amt),
                          onTap: () async {
                            final v = await _editText(
                              'Amount',
                              amt?.toStringAsFixed(2) ?? '',
                              number: true,
                            );
                            final n = double.tryParse(v ?? '');
                            if (n != null) setState(() => _amountOv = n);
                          },
                        ),
                        Divider(height: 1, color: AppTheme.resolveColor(AppColors.border)),
                        _row(
                          'Category',
                          _category ?? '—',
                          onTap: () async {
                            final v =
                              await _pickFromList('Category', cats, categories: true);
                            if (v != null) setState(() => _categoryOv = v);
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: _chip(_whenLabel, _pickWhen)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _chip(_method?.title ?? 'Select method', () async {
                          final v = await showPaymentMethodPicker(
                            context,
                            selectedId: _method?.id,
                          );
                          if (v != null) setState(() => _method = v);
                        }),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  Center(
                    child: Text(
                      'Not right?',
                      style: AppTheme.body(12.5, color: AppTheme.resolveColor(AppColors.textMuted)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Center(
                    child: Text(
                      'Tap to adjust before saving.',
                      style: AppTheme.body(12.5, color: AppTheme.resolveColor(AppColors.textFaint)),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: PrimaryButton(
                label: 'Save transaction',
                color: AppTheme.resolveColor(AppColors.sage),
                onPressed: _canSave ? _save : null,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _setType(TxType t) => setState(() {
    _type = t;
    _categoryOv = null;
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

  Widget _row(String label, String value, {required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 14),
        child: Row(
          children: [
            Text(label, style: AppTheme.body(13, color: AppTheme.resolveColor(AppColors.textMuted))),
            const Spacer(),
            Text(value, style: AppTheme.body(13, weight: FontWeight.w800)),
          ],
        ),
      ),
    );
  }

  Widget _chip(String text, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 44,
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: AppTheme.resolveColor(AppColors.paper),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
        ),
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppTheme.body(12, color: AppTheme.resolveColor(AppColors.textMuted)),
        ),
      ),
    );
  }
}