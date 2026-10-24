import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// ———— or continue with ————
class OrDivider extends StatelessWidget {
  const OrDivider({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Divider(color: AppTheme.resolveColor(AppColors.border), thickness: 1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Text(
            'or continue with',
            style: AppTheme.body(12, color: AppTheme.resolveColor(AppColors.textFaint)),
          ),
        ),
        Expanded(child: Divider(color: AppTheme.resolveColor(AppColors.border), thickness: 1)),
      ],
    );
  }
}