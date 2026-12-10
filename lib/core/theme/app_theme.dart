import 'package:flutter/material.dart';

abstract final class AppColors {
  static const forest = Color(0xFF173F35);
  static const emerald = Color(0xFF2E8B57);
  static const mountainBlue = Color(0xFF4682B4);
  static const sand = Color(0xFFF5F1E8);
  static const warning = Color(0xFFF59E0B);
  static const emergency = Color(0xFFDC2626);
}

abstract final class AppTheme {
  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final isLight = brightness == Brightness.light;
    final seeded = ColorScheme.fromSeed(
        seedColor: AppColors.emerald, brightness: brightness);
    final scheme = isLight
        ? seeded.copyWith(
            primary: AppColors.forest,
            secondary: AppColors.emerald,
            tertiary: AppColors.mountainBlue,
            error: AppColors.emergency,
            surface: AppColors.sand,
          )
        : seeded.copyWith(error: const Color(0xFFF87171));
    final card = isLight ? Colors.white : scheme.surfaceContainerHigh;

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surface,
      cardTheme: CardThemeData(
        color: card,
        elevation: 0,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        centerTitle: false,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 52)),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(minimumSize: const Size(48, 52)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: card,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      ),
    );
  }
}
