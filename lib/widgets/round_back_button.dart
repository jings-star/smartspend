import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Small rounded "<" button at the top left.
class RoundBackButton extends StatelessWidget {
  /// What happens on tap. Default: go back to the previous page.
  final VoidCallback? onTap;

  const RoundBackButton({super.key, this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap ?? () => Navigator.maybePop(context),
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: AppTheme.resolveColor(AppColors.paper),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.resolveColor(AppColors.border)),
        ),
        child: Icon(Icons.chevron_left, size: 22, color: AppTheme.resolveColor(AppColors.text)),
      ),
    );
  }
}