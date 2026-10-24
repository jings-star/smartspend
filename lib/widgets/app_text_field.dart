import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';

/// Label on top, rounded box below, icon on the left.
/// If isPassword is true, an eye button on the right shows/hides the text.
class AppTextField extends StatefulWidget {
  final String label;
  final String hint;
  final IconData icon;
  final TextEditingController controller;
  final bool isPassword;
  final TextInputType keyboardType;
  final TextInputAction textInputAction;
  final String? Function(String?)? validator;

  const AppTextField({
    super.key,
    required this.label,
    required this.hint,
    required this.icon,
    required this.controller,
    this.isPassword = false,
    this.keyboardType = TextInputType.text,
    this.textInputAction = TextInputAction.next,
    this.validator,
  });

  @override
  State<AppTextField> createState() => _AppTextFieldState();
}

class _AppTextFieldState extends State<AppTextField> {
  bool _hidden = true;

  OutlineInputBorder _border(Color color) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(color: color),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: AppTheme.body(13, weight: FontWeight.w700)),
        const SizedBox(height: 8),
        TextFormField(
          controller: widget.controller,
          obscureText: widget.isPassword && _hidden,
          keyboardType: widget.keyboardType,
          textInputAction: widget.textInputAction,
          validator: widget.validator,
          style: AppTheme.body(14),
          cursorColor: AppTheme.resolveColor(AppColors.terracotta),
          decoration: InputDecoration(
            hintText: widget.hint,
            hintStyle: AppTheme.body(14, color: AppTheme.resolveColor(AppColors.textFaint)),
            filled: true,
            fillColor: AppTheme.resolveColor(AppColors.paper),
            contentPadding: const EdgeInsets.symmetric(vertical: 16),
            prefixIcon: Icon(
              widget.icon,
              size: 20,
              color: AppTheme.resolveColor(AppColors.terracottaDark),
            ),
            suffixIcon: widget.isPassword
                ? IconButton(
                    icon: Icon(
                      _hidden
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                      size: 20,
                      color: AppTheme.resolveColor(AppColors.textFaint),
                    ),
                    onPressed: () => setState(() => _hidden = !_hidden),
                  )
                : null,
            border: _border(AppTheme.resolveColor(AppColors.border)),
            enabledBorder: _border(AppTheme.resolveColor(AppColors.border)),
            focusedBorder: _border(AppTheme.resolveColor(AppColors.terracotta)),
            errorBorder: _border(AppTheme.resolveColor(AppColors.coral)),
            focusedErrorBorder: _border(AppTheme.resolveColor(AppColors.coral)),
            errorStyle: AppTheme.body(12, color: AppTheme.resolveColor(AppColors.coral)),
          ),
        ),
      ],
    );
  }
}