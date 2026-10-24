import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import 'outline_action_button.dart';
import 'primary_button.dart';

/// Generic "are you sure you want to delete this?" dialog.
/// Returns true only if the user taps Delete.
///
///   final ok = await showConfirmDeleteDialog(
///     context,
///     title: 'Delete this category?',
///     message: "This can't be undone.",
///   );
Future<bool> showConfirmDeleteDialog(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: AppTheme.resolveColor(AppColors.paper),
      insetPadding: const EdgeInsets.symmetric(horizontal: 32),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                color: AppTheme.resolveColor(AppColors.coralTint),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.delete_outline,
                  size: 20, color: AppTheme.resolveColor(AppColors.coral)),
            ),
            const SizedBox(height: 14),
            Text(title,
                textAlign: TextAlign.center, style: AppTheme.heading(17)),
            const SizedBox(height: 8),
            Text(message,
                textAlign: TextAlign.center,
                style: AppTheme.body(11.5, color: AppTheme.resolveColor(AppColors.textMuted))),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlineActionButton(
                    label: 'Cancel',
                    borderColor: AppTheme.resolveColor(AppColors.border),
                    textColor: AppTheme.resolveColor(AppColors.text),
                    onPressed: () => Navigator.pop(ctx, false),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: PrimaryButton(
                    label: 'Delete',
                    color: AppTheme.resolveColor(AppColors.coral),
                    onPressed: () => Navigator.pop(ctx, true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return result ?? false;
}