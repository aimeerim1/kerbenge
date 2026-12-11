import 'package:flutter/material.dart';

/// Sunset palette: warm light over dark rock.
abstract final class AppColors {
  static const accent = Color(0xFFFF5B37);
  static const onAccent = Color(0xFF1C0B06);
  static const rock = Color(0xFF0D0B0A);
  static const card = Color(0xFF211B18);
  static const cream = Color(0xFFF7EFEA);
  static const peach = Color(0xFFFFE2B8);
  static const night = Color(0xFF1B1A35);
  static const lilac = Color(0xFF8F86CF);

  // Shyrdak felt colours, for ornaments only.
  static const ochre = Color(0xFFD9A441);
  static const shyrdakRed = Color(0xFF8E2018);

  // Meaning of colours in notices and risk levels.
  static const emerald = Color(0xFF3FAE74);
  static const mountainBlue = lilac;
  static const warning = Color(0xFFF59E0B);
  static const emergency = Color(0xFFE5402B);
}

abstract final class AppTheme {
  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final ink = isDark ? AppColors.cream : const Color(0xFF241A16);
    final surface = isDark ? AppColors.rock : const Color(0xFFFBF3EC);
    final card = isDark ? AppColors.card : Colors.white;
    final scheme = ColorScheme.fromSeed(
            seedColor: AppColors.accent, brightness: brightness)
        .copyWith(
      primary: isDark ? AppColors.accent : const Color(0xFFC8391A),
      onPrimary: isDark ? AppColors.onAccent : Colors.white,
      secondary: isDark ? const Color(0xFFFF8A65) : const Color(0xFFC8391A),
      secondaryContainer:
          isDark ? const Color(0xFF4A2A21) : const Color(0xFFFFD9CC),
      onSecondaryContainer: ink,
      error: isDark ? const Color(0xFFFF7A66) : AppColors.emergency,
      surface: surface,
      onSurface: ink,
      surfaceContainerHighest:
          isDark ? const Color(0xFF322925) : const Color(0xFFEFE2D8),
    );
    final base = ThemeData(brightness: brightness, fontFamily: 'Golos');
    const display = TextStyle(
        fontFamily: 'Display', fontWeight: FontWeight.w700, height: 1.1);
    final text = base.textTheme
        .apply(bodyColor: ink, displayColor: ink, fontFamily: 'Golos')
        .copyWith(
          displaySmall: display.copyWith(fontSize: 44, color: ink),
          headlineMedium: display.copyWith(fontSize: 38, color: ink),
          titleLarge: display.copyWith(fontSize: 26, color: ink),
        );
    const pill = StadiumBorder();
    const label = TextStyle(
        fontFamily: 'Golos', fontSize: 16, fontWeight: FontWeight.w700);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Golos',
      colorScheme: scheme,
      textTheme: text,
      scaffoldBackgroundColor: surface,
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: ink,
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: display.copyWith(fontSize: 28, color: ink),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
            minimumSize: const Size(48, 58), shape: pill, textStyle: label),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(48, 58),
          shape: pill,
          textStyle: label,
          foregroundColor: ink,
          side: const BorderSide(color: AppColors.lilac, width: 1.4),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide.none,
        ),
      ),
    );
  }
}
