import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/validators.dart';
import '../widgets/icon_badge.dart';
import '../widgets/outline_action_button.dart';
import '../widgets/primary_button.dart';
import '../widgets/round_back_button.dart';

class ForgotPasswordScreen extends StatefulWidget {
  /// If the user already typed an email on the login screen, we reuse it.
  final String initialEmail;

  const ForgotPasswordScreen({super.key, this.initialEmail = ''});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _emailController;
  final _auth = AuthService();
  bool _loading = false;
  bool _linkSent = false; // becomes true after the link is sent

  @override
  void initState() {
    super.initState();
    _emailController = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  void _showMessage(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Pop-up shown after the reset link is sent.
  Future<void> _showSuccessDialog(String email) {
    return showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.resolveColor(AppColors.paper),
        insetPadding: const EdgeInsets.symmetric(horizontal: 28),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconBadge(
                icon: Icons.mark_email_read_outlined,
                background: AppTheme.resolveColor(AppColors.sageTint),
                iconColor: AppTheme.resolveColor(AppColors.sage),
              ),
              const SizedBox(height: 16),
              Text('Check your email',
                  textAlign: TextAlign.center, style: AppTheme.heading(22)),
              const SizedBox(height: 10),
              Text(
                'Reset link sent to',
                textAlign: TextAlign.center,
                style: AppTheme.body(13, color: AppTheme.resolveColor(AppColors.textMuted)),
              ),
              const SizedBox(height: 2),
              Text(
                email,
                textAlign: TextAlign.center,
                style: AppTheme.body(14, weight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              Text(
                'The link expires in 1 hour. Check your spam folder if you don\'t see it.',
                textAlign: TextAlign.center,
                style: AppTheme.body(12, color: AppTheme.resolveColor(AppColors.textFaint)),
              ),
              const SizedBox(height: 22),
              PrimaryButton(
                label: 'OK',
                color: AppTheme.resolveColor(AppColors.sage),
                onPressed: () => Navigator.pop(ctx),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _sendLink() async {
    if (!_formKey.currentState!.validate()) return;

    final email = _emailController.text.trim();
    setState(() => _loading = true);
    try {
      await _auth.sendPasswordReset(email: email);
      if (!mounted) return;
      setState(() => _linkSent = true);
      await _showSuccessDialog(email);
    } catch (e) {
      if (!mounted) return;
      _showMessage(e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  OutlineInputBorder _border(Color color) {
    return OutlineInputBorder(
      borderRadius: BorderRadius.circular(16),
      borderSide: BorderSide(color: color),
    );
  }

  @override
  Widget build(BuildContext context) {
    final labelStyle = AppTheme.body(
      11,
      weight: FontWeight.w700,
      color: AppTheme.resolveColor(AppColors.textMuted),
    ).copyWith(letterSpacing: 0.6);

    return Scaffold(
      backgroundColor: AppTheme.resolveColor(AppColors.paper),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 12),
                      const Align(
                        alignment: Alignment.centerLeft,
                        child: RoundBackButton(),
                      ),
                      const SizedBox(height: 24),
                      const Center(child: IconBadge(icon: Icons.lock_outline)),
                      const SizedBox(height: 16),
                      Text(
                        'Reset your password',
                        textAlign: TextAlign.center,
                        style: AppTheme.heading(24),
                      ),
                      const SizedBox(height: 10),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          "Enter the email on your account and we'll send a link to reset it.",
                          textAlign: TextAlign.center,
                          style: AppTheme.body(13, color: AppTheme.resolveColor(AppColors.textMuted)),
                        ),
                      ),
                      const SizedBox(height: 28),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        textInputAction: TextInputAction.done,
                        validator: Validators.email,
                        onFieldSubmitted: (_) => _loading ? null : _sendLink(),
                        style: AppTheme.body(15),
                        cursorColor: AppTheme.resolveColor(AppColors.terracotta),
                        decoration: InputDecoration(
                          labelText: 'EMAIL ADDRESS',
                          labelStyle: labelStyle,
                          floatingLabelStyle: labelStyle,
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          hintText: 'name@example.com',
                          hintStyle:
                              AppTheme.body(15, color: AppTheme.resolveColor(AppColors.textFaint)),
                          filled: true,
                          fillColor: AppTheme.resolveColor(AppColors.paper),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 18,
                          ),
                          border: _border(AppTheme.resolveColor(AppColors.border)),
                          enabledBorder: _border(AppTheme.resolveColor(AppColors.border)),
                          focusedBorder: _border(AppTheme.resolveColor(AppColors.terracotta)),
                          errorBorder: _border(AppTheme.resolveColor(AppColors.coral)),
                          focusedErrorBorder: _border(AppTheme.resolveColor(AppColors.coral)),
                          errorStyle: AppTheme.body(12, color: AppTheme.resolveColor(AppColors.coral)),
                        ),
                      ),
                      const SizedBox(height: 10),
                  
                      const SizedBox(height: 16),
                      PrimaryButton(
                        label: _linkSent ? 'Resend link' : 'Send reset link',
                        loading: _loading,
                        onPressed: _sendLink,
                      ),
                      const SizedBox(height: 12),
                      OutlineActionButton(
                        label: 'Back to login',
                        onPressed: () => Navigator.pop(context),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}