import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'app_colors.dart';

class AppTheme {
  static bool isDark = false;

  static Color resolveColor(Color? color) {
    final c = color ?? AppColors.text;
    if (!isDark) return c;
    return switch (c) {
      AppColors.text => AppColors.darkText,
      AppColors.textMuted => AppColors.darkTextMuted,
      AppColors.textFaint => AppColors.darkTextFaint,
      AppColors.background => AppColors.darkBackground,
      AppColors.backgroundDeep => AppColors.darkBackgroundDeep,
      AppColors.paper => AppColors.darkPaper,
      AppColors.border => AppColors.darkBorder,
      AppColors.terracotta => AppColors.darkTerracotta,
      AppColors.terracottaDark => AppColors.darkTerracottaDark,
      AppColors.terracottaTint => AppColors.darkTerracottaTint,
      AppColors.sage => AppColors.darkSage,
      AppColors.sageTint => AppColors.darkSageTint,
      AppColors.coral => AppColors.darkCoral,
      AppColors.coralTint => AppColors.darkCoralTint,
      AppColors.gold => AppColors.darkGold,
      AppColors.goldTint => AppColors.darkGoldTint,
      _ => c,
    };
  }

  static ThemeData get light {
    final base = ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: AppColors.background,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.terracotta,
        surface: AppColors.paper,
        surfaceContainerHighest: AppColors.paper,
        outlineVariant: AppColors.border,
      ),
    );
    return base.copyWith(
      textTheme: GoogleFonts.manropeTextTheme(
        base.textTheme,
      ).apply(bodyColor: AppColors.text, displayColor: AppColors.text),
    );
  }

  static ThemeData get dark {
    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      scaffoldBackgroundColor: AppColors.darkBackground,
      colorScheme: ColorScheme.fromSeed(
        seedColor: AppColors.darkTerracotta,
        brightness: Brightness.dark,
        surface: AppColors.darkPaper,
        surfaceContainerHighest: AppColors.darkPaper,
        outlineVariant: AppColors.darkBorder,
      ),
    );
    return base.copyWith(
      textTheme: GoogleFonts.manropeTextTheme(
        base.textTheme,
      ).apply(bodyColor: AppColors.darkText, displayColor: AppColors.darkText),
    );
  }

  /// Headings use Fraunces.
  static TextStyle heading(double size, {Color? color}) {
    return GoogleFonts.fraunces(
      fontSize: size,
      fontWeight: FontWeight.w700,
      color: resolveColor(color),
    );
  }

  /// Everything else uses Manrope.
  static TextStyle body(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color? color,
  }) {
    return GoogleFonts.manrope(
      fontSize: size,
      fontWeight: weight,
      color: resolveColor(color),
    );
  }
}
