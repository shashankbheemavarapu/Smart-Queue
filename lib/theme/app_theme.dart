import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'app_colors.dart';

class AppTheme {
  static final _lightColors = AppThemeColors(
    primary: const Color(0xFF0A84FF),
    secondary: const Color(0xFF00D1FF),
    neonBlue: const Color(0xFF00F0FF),
    iceBlue: const Color(0xFFE5F7FF),
    background: const Color(0xFFF7FAFF),
    accent: const Color(0xFFEAF6FF),
    cardBackground: const Color(0xFFFFFFFF),
    darkBackground: const Color(0xFF0B0F19),
    textPrimary: const Color(0xFF1E293B),
    textSecondary: const Color(0xFF64748B),
    textLight: const Color(0xFFFFFFFF),
    success: const Color(0xFF10B981),
    warning: const Color(0xFFF59E0B),
    error: const Color(0xFFEF4444),
    info: const Color(0xFF3B82F6),
    primaryGradient: const LinearGradient(
      colors: [Color(0xFF0A84FF), Color(0xFF00D1FF)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    glassGradient: const LinearGradient(
      colors: [
        Color(0x99FFFFFF),
        Color(0x33FFFFFF),
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
  );

  static final _darkColors = AppThemeColors(
    primary: const Color(0xFF0A84FF), // Keep primary mostly the same or slightly adjusted
    secondary: const Color(0xFF00D1FF),
    neonBlue: const Color(0xFF00F0FF), // Cyan neon highlight
    iceBlue: const Color(0xFF1E293B), // Darker ice blue for dark mode
    background: const Color(0xFF0A0F1A), // AMOLED-friendly dark background
    accent: const Color(0xFF111827),
    cardBackground: const Color(0xFF161B22), // Dark card background
    darkBackground: const Color(0xFF0D1117),
    textPrimary: const Color(0xFFFFFFFF), // White text for dark mode
    textSecondary: const Color(0xFF9CA3AF),
    textLight: const Color(0xFFFFFFFF),
    success: const Color(0xFF10B981),
    warning: const Color(0xFFF59E0B),
    error: const Color(0xFFEF4444),
    info: const Color(0xFF3B82F6),
    primaryGradient: const LinearGradient(
      colors: [Color(0xFF00F0FF), Color(0xFF0A84FF)], // More neon for dark mode
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
    glassGradient: const LinearGradient(
      colors: [
        Color(0x1AFFFFFF), // Darker glass effect
        Color(0x05FFFFFF),
      ],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    ),
  );

  static ThemeData get lightTheme {
    return ThemeData(
      brightness: Brightness.light,
      primaryColor: _lightColors.primary,
      scaffoldBackgroundColor: _lightColors.background,
      textTheme: GoogleFonts.interTextTheme().copyWith(
        displayLarge: GoogleFonts.outfit(
          fontSize: 32,
          fontWeight: FontWeight.bold,
          color: _lightColors.textPrimary,
        ),
        displayMedium: GoogleFonts.outfit(
          fontSize: 28,
          fontWeight: FontWeight.bold,
          color: _lightColors.textPrimary,
        ),
        titleLarge: GoogleFonts.outfit(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: _lightColors.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          color: _lightColors.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          color: _lightColors.textSecondary,
        ),
      ),
      colorScheme: ColorScheme.light(
        primary: _lightColors.primary,
        secondary: _lightColors.secondary,
        surface: _lightColors.cardBackground,
        error: _lightColors.error,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: _lightColors.primary,
          foregroundColor: _lightColors.textLight,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: _lightColors.textPrimary),
      ),
      cardTheme: CardThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        elevation: 0,
        color: _lightColors.cardBackground,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        backgroundColor: _lightColors.cardBackground,
      ),
      extensions: <ThemeExtension<AppThemeColors>>[
        _lightColors,
      ],
    );
  }

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      primaryColor: _darkColors.primary,
      scaffoldBackgroundColor: _darkColors.background,
      textTheme: GoogleFonts.interTextTheme(ThemeData.dark().textTheme).copyWith(
        displayLarge: GoogleFonts.outfit(
          fontSize: 32,
          fontWeight: FontWeight.bold,
          color: _darkColors.textPrimary,
        ),
        displayMedium: GoogleFonts.outfit(
          fontSize: 28,
          fontWeight: FontWeight.bold,
          color: _darkColors.textPrimary,
        ),
        titleLarge: GoogleFonts.outfit(
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: _darkColors.textPrimary,
        ),
        bodyLarge: TextStyle(
          fontSize: 16,
          color: _darkColors.textPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          color: _darkColors.textSecondary,
        ),
      ),
      colorScheme: ColorScheme.dark(
        primary: _darkColors.primary,
        secondary: _darkColors.secondary,
        surface: _darkColors.cardBackground,
        error: _darkColors.error,
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: _darkColors.primary,
          foregroundColor: _darkColors.textLight,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 24),
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: true,
        iconTheme: IconThemeData(color: _darkColors.textPrimary),
      ),
      cardTheme: CardThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        elevation: 0,
        color: _darkColors.cardBackground,
      ),
      dialogTheme: DialogThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
        ),
        backgroundColor: _darkColors.cardBackground,
      ),
      extensions: <ThemeExtension<AppThemeColors>>[
        _darkColors,
      ],
    );
  }
}
