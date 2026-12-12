import 'package:flutter/material.dart';

import '../models/payment_method.dart';
import '../screens/payment_method_form_screen.dart';
import '../services/payment_repository.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../theme/payment_type_style.dart';


Future<PaymentMethod?> showPaymentMethodPicker(
  BuildContext context, {
  String? selectedId,
}) {
  final repo = PaymentRepository.instance;

  return showModalBottomSheet<PaymentMethod>(
    context: context,
    backgroundColor: AppTheme.resolveColor(AppColors.paper),
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (sheetContext) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
        // Rebuilds by itself when a method is added/edited/deleted.
        child: ListenableBuilder(
          listenable: repo,
          builder: (_, __) {
            final methods = repo.methods;

            Future<void> addNew() async {
              final before = methods.map((m) => m.id).toSet();
              await Navigator.push(
                sheetContext,
                MaterialPageRoute(
                  builder: (_) => const PaymentMethodFormScreen(),
                ),
              );
              if (!sheetContext.mounted) return;
              // If a method was created, select it straight away.
              for (final m in repo.methods) {
                if (!before.contains(m.id)) {
                  Navigator.pop(sheetContext, m);
                  return;
                }
              }
            }

            return Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Payment method', style: AppTheme.heading(18)),
                const SizedBox(height: 8),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final m in methods)
                        _MethodTile(
                          method: m,
                          selected: m.id == selectedId,
                          onTap: () => Navigator.pop(sheetContext, m),
                        ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          Icons.add_circle_outline,
                          color: AppTheme.resolveColor(AppColors.terracottaDark),
                        ),
                        title: Text(
                          'Add payment method',
                          style: AppTheme.body(
                            14,
                            weight: FontWeight.w700,
                            color:
                                AppTheme.resolveColor(AppColors.terracottaDark),
                          ),
                        ),
                        onTap: addNew,
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );
}

class _MethodTile extends StatelessWidget {
  final PaymentMethod method;
  final bool selected;
  final VoidCallback onTap;

  const _MethodTile({
    required this.method,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: method.type.tint,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(method.type.icon, size: 18, color: method.type.iconColor),
      ),
      title: Wrap(
        spacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(method.title, style: AppTheme.body(14, weight: FontWeight.w600)),
          if (method.isDefault)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.resolveColor(AppColors.terracottaTint),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Default',
                style: AppTheme.body(
                  11,
                  weight: FontWeight.w700,
                  color: AppTheme.resolveColor(AppColors.terracottaDark),
                ),
              ),
            ),
        ],
      ),
      trailing: selected
          ? Icon(
              Icons.check_circle,
              color: AppTheme.resolveColor(AppColors.terracottaDark),
            )
          : null,
      onTap: onTap,
    );
  }
}
