import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';


class MoneyInputFormatter extends TextInputFormatter {
  const MoneyInputFormatter();

  static final RegExp _valid = RegExp(r'^\d*\.?\d{0,2}$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (_valid.hasMatch(newValue.text)) return newValue;

    _MoneyErrorToast.show(_messageFor(newValue.text));
    return oldValue;
  }

  static String _messageFor(String text) {
    if (text.contains('-')) {
      return 'Negative amounts are not allowed';
    }
    if (RegExp(r'[^0-9.]').hasMatch(text)) {
      return 'Numbers only. No letters, commas or symbols';
    }
    if ('.'.allMatches(text).length > 1) {
      return 'Only one decimal point is allowed';
    }
    return 'Maximum 2 decimal places';
  }
}

const moneyFormatter = MoneyInputFormatter();


void showMoneyError(String message) => _MoneyErrorToast.show(message);


class _MoneyErrorToast {
  static OverlayEntry? _entry;
  static String? _message;
  static Timer? _timer;

  static void show(String message) {
    Future.microtask(() {
      if (_entry != null && _entry!.mounted && _message == message) {
        _restartTimer();
        return;
      }

      final context = FocusManager.instance.primaryFocus?.context;
      if (context == null) return;
      final overlay = Overlay.maybeOf(context);
      if (overlay == null) return;

      _hide();
      _message = message;
      _entry = OverlayEntry(
        builder: (_) => _MoneyErrorBanner(message: message),
      );
      overlay.insert(_entry!);
      _restartTimer();
    });
  }

  static void _restartTimer() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 2), _hide);
  }

  static void _hide() {
    _timer?.cancel();
    _timer = null;
    final entry = _entry;
    _entry = null;
    _message = null;
    if (entry != null) {
      if (entry.mounted) entry.remove();
      entry.dispose();
    }
  }
}

class _MoneyErrorBanner extends StatelessWidget {
  final String message;
  const _MoneyErrorBanner({required this.message});

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.of(context).padding.top + 12;
    return Positioned(
      top: top,
      left: 16,
      right: 16,
      child: IgnorePointer(
        child: Material(
          type: MaterialType.transparency,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 180),
            builder: (context, t, child) => Opacity(
              opacity: t,
              child: Transform.translate(
                offset: Offset(0, (1 - t) * -12),
                child: child,
              ),
            ),
            child: Container(
              padding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: AppColors.coral,
                borderRadius: BorderRadius.circular(14),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x33000000),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Icon(Icons.error_outline,
                      color: Colors.white, size: 18),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      message,
                      style: AppTheme.body(
                        13,
                        weight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
