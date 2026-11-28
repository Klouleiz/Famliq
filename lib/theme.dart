import 'package:flutter/material.dart';

/// Famliq V1 design tokens (Developer Handoff · Design tokens).
class FamliqColors {
  static const accent = Color(0xFF6C5CE7);
  static const accentText = Color(0xFF5B4BD6);
  static const accentSoft = Color(0xFFEEECFF);
  static const accentDark = Color(0xFFB9B0FF);
  static const ink = Color(0xFF0F172A);
  static const muted = Color(0xFF64748B);
  static const line = Color(0xFFE6E8F0);
  static const canvas = Color(0xFFF7F8FC);
  static const canvasDark = Color(0xFF0D0B1E);
  static const surfaceDark = Color(0xFF1C1936);
  static const lineDark = Color(0xFF2B2950);
  static const success = Color(0xFF059669);
  static const warning = Color(0xFFD97706);
  static const danger = Color(0xFFE11D48);
}

ThemeData famliqTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: FamliqColors.accent,
    brightness: brightness,
  ).copyWith(
    primary: dark ? FamliqColors.accentDark : FamliqColors.accent,
    onPrimary: dark ? FamliqColors.canvasDark : Colors.white,
    secondaryContainer: dark ? const Color(0xFF24204A) : FamliqColors.accentSoft,
    onSecondaryContainer: dark ? FamliqColors.accentDark : FamliqColors.accentText,
    surface: dark ? FamliqColors.surfaceDark : Colors.white,
    onSurface: dark ? const Color(0xFFE9E8F5) : FamliqColors.ink,
    onSurfaceVariant: dark ? const Color(0xFFA5A3C2) : FamliqColors.muted,
    outlineVariant: dark ? FamliqColors.lineDark : FamliqColors.line,
    error: FamliqColors.danger,
  );
  const pill = StadiumBorder();
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: brightness);
  return base.copyWith(
    scaffoldBackgroundColor: dark ? FamliqColors.canvasDark : FamliqColors.canvas,
    textTheme: base.textTheme.apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
    ).copyWith(
      headlineMedium: base.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.6),
      headlineSmall: base.textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w600, letterSpacing: -0.4),
      titleLarge: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
      titleMedium: base.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      centerTitle: true,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: scheme.outlineVariant)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: scheme.outlineVariant)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(22), borderSide: BorderSide(color: scheme.primary, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      minimumSize: const Size(64, 56),
      shape: pill,
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    )),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      minimumSize: const Size(64, 52),
      shape: pill,
      side: BorderSide(color: scheme.outlineVariant),
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
    )),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(
      foregroundColor: dark ? FamliqColors.accentDark : FamliqColors.accentText,
      textStyle: const TextStyle(fontWeight: FontWeight.w600),
    )),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(22),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(shape: pill),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
