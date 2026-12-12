import 'package:flutter/material.dart';

class AppThemeColors extends ThemeExtension<AppThemeColors> {
  final Color primary;
  final Color secondary;
  final Color neonBlue;
  final Color iceBlue;
  final Color background;
  final Color accent;
  final Color cardBackground;
  final Color darkBackground;
  final Color textPrimary;
  final Color textSecondary;
  final Color textLight;
  final Color success;
  final Color warning;
  final Color error;
  final Color info;
  final LinearGradient primaryGradient;
  final LinearGradient glassGradient;

  const AppThemeColors({
    required this.primary,
    required this.secondary,
    required this.neonBlue,
    required this.iceBlue,
    required this.background,
    required this.accent,
    required this.cardBackground,
    required this.darkBackground,
    required this.textPrimary,
    required this.textSecondary,
    required this.textLight,
    required this.success,
    required this.warning,
    required this.error,
    required this.info,
    required this.primaryGradient,
    required this.glassGradient,
  });

  @override
  ThemeExtension<AppThemeColors> copyWith({
    Color? primary,
    Color? secondary,
    Color? neonBlue,
    Color? iceBlue,
    Color? background,
    Color? accent,
    Color? cardBackground,
    Color? darkBackground,
    Color? textPrimary,
    Color? textSecondary,
    Color? textLight,
    Color? success,
    Color? warning,
    Color? error,
    Color? info,
    LinearGradient? primaryGradient,
    LinearGradient? glassGradient,
  }) {
    return AppThemeColors(
      primary: primary ?? this.primary,
      secondary: secondary ?? this.secondary,
      neonBlue: neonBlue ?? this.neonBlue,
      iceBlue: iceBlue ?? this.iceBlue,
      background: background ?? this.background,
      accent: accent ?? this.accent,
      cardBackground: cardBackground ?? this.cardBackground,
      darkBackground: darkBackground ?? this.darkBackground,
      textPrimary: textPrimary ?? this.textPrimary,
      textSecondary: textSecondary ?? this.textSecondary,
      textLight: textLight ?? this.textLight,
      success: success ?? this.success,
      warning: warning ?? this.warning,
      error: error ?? this.error,
      info: info ?? this.info,
      primaryGradient: primaryGradient ?? this.primaryGradient,
      glassGradient: glassGradient ?? this.glassGradient,
    );
  }

  @override
  ThemeExtension<AppThemeColors> lerp(
    covariant ThemeExtension<AppThemeColors>? other,
    double t,
  ) {
    if (other is! AppThemeColors) {
      return this;
    }
    return AppThemeColors(
      primary: Color.lerp(primary, other.primary, t)!,
      secondary: Color.lerp(secondary, other.secondary, t)!,
      neonBlue: Color.lerp(neonBlue, other.neonBlue, t)!,
      iceBlue: Color.lerp(iceBlue, other.iceBlue, t)!,
      background: Color.lerp(background, other.background, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      cardBackground: Color.lerp(cardBackground, other.cardBackground, t)!,
      darkBackground: Color.lerp(darkBackground, other.darkBackground, t)!,
      textPrimary: Color.lerp(textPrimary, other.textPrimary, t)!,
      textSecondary: Color.lerp(textSecondary, other.textSecondary, t)!,
      textLight: Color.lerp(textLight, other.textLight, t)!,
      success: Color.lerp(success, other.success, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
      info: Color.lerp(info, other.info, t)!,
      primaryGradient: LinearGradient.lerp(
        primaryGradient,
        other.primaryGradient,
        t,
      )!,
      glassGradient: LinearGradient.lerp(
        glassGradient,
        other.glassGradient,
        t,
      )!,
    );
  }
}

extension AppThemeColorsExtension on BuildContext {
  AppThemeColors get colors => Theme.of(this).extension<AppThemeColors>()!;
}

// Keep a backward compatible static map temporarily if needed, but we will migrate to context.colors
class AppColors {
  // Primary & Secondary
  static const Color primary = Color(0xFF0A84FF);
  static const Color secondary = Color(0xFF00D1FF);

  // Accents
  static const Color neonBlue = Color(0xFF00F0FF);
  static const Color iceBlue = Color(0xFFE5F7FF);

  // Backgrounds
  static const Color background = Color(0xFFF7FAFF);
  static const Color accent = Color(0xFFEAF6FF);
  static const Color cardBackground = Color(0xFFFFFFFF);
  static const Color darkBackground = Color(0xFF0B0F19);

  // Text Colors
  static const Color textPrimary = Color(0xFF1E293B);
  static const Color textSecondary = Color(0xFF64748B);
  static const Color textLight = Color(0xFFFFFFFF);

  // Status Colors
  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);

  // Gradients
  static const LinearGradient primaryGradient = LinearGradient(
    colors: [primary, secondary],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const LinearGradient glassGradient = LinearGradient(
    colors: [Color(0x99FFFFFF), Color(0x33FFFFFF)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}
