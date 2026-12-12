import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import '../theme/app_theme.dart';
import '../widgets/primary_button.dart';
import '../widgets/slim_progress_bar.dart';
import 'landing_screen.dart';


class IntroScreen extends StatefulWidget {
  const IntroScreen({super.key});

  @override
  State<IntroScreen> createState() => _IntroScreenState();
}

class _IntroScreenState extends State<IntroScreen> {
  static const _slides = [
    _Slide(
      icon: Icons.receipt_long_outlined,
      title: 'Track every ringgit',
      text: 'Log what you spend and earn in seconds, and see where your money goes.',
    ),
    _Slide(
      icon: Icons.auto_awesome,
      title: 'Smart help, made for you',
      text: 'Automatic categories, budget tips and insights that fit how you handle money.',
    ),
    _Slide(
      icon: Icons.savings_outlined,
      title: 'Reach your goals',
      text: 'Set budgets and savings goals. Next, choose how to continue, then answer a few quick questions.',
    ),
  ];

  final _controller = PageController();
  int _page = 0;
  bool _showChoice = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_page < _slides.length - 1) {
      _controller.animateToPage(
        _page + 1,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    } else {
      setState(() => _showChoice = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_showChoice) return const LandingScreen();

    final isLast = _page == _slides.length - 1;

    return Scaffold(
      backgroundColor: AppTheme.resolveColor(AppColors.background),
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 8, 0),
              child: Row(
                children: [
                  Expanded(
                    child: SlimProgressBar(value: (_page + 1) / _slides.length),
                  ),
                  TextButton(
                    onPressed: () => setState(() => _showChoice = true),
                    child: Text(
                      'Skip',
                      style: AppTheme.body(
                        13,
                        weight: FontWeight.w700,
                        color: AppTheme.resolveColor(AppColors.textMuted),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: _slides,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
              child: PrimaryButton(
                label: isLast ? 'Get Started' : 'Next',
                onPressed: _next,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Slide extends StatelessWidget {
  final IconData icon;
  final String title;
  final String text;

  const _Slide({required this.icon, required this.title, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 112,
            height: 112,
            decoration: BoxDecoration(
              color: AppTheme.resolveColor(AppColors.terracottaTint),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 48, color: AppTheme.resolveColor(AppColors.terracottaDark)),
          ),
          const SizedBox(height: 32),
          Text(title, textAlign: TextAlign.center, style: AppTheme.heading(26)),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: AppTheme.body(14, color: AppTheme.resolveColor(AppColors.textMuted))
                .copyWith(height: 1.5),
          ),
        ],
      ),
    );
  }
}
