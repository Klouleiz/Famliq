import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Famliq V1 design tokens (Developer Handoff · Design tokens).
class FamliqColors {
  static const accent = Color(0xFF6C5CE7);
  static const accentText = Color(0xFF5B4BD6);
  static const accentSoft = Color(0xFFEEECFF);
  static const accentDark = Color(0xFFB9B0FF);
  static const ink = Color(0xFF0F172A);
  static const muted = Color(0xFF64748B);
  static const line = Color(0xFFE9EBF3);
  static const canvas = Color(0xFFF6F7FB);
  static const canvasDark = Color(0xFF0D0B1E);
  static const surfaceDark = Color(0xFF1C1936);
  static const lineDark = Color(0xFF2B2950);
  static const success = Color(0xFF059669);
  static const warning = Color(0xFFD97706);
  static const danger = Color(0xFFE11D48);
  static const info = Color(0xFF2563EB);
  static const teal = Color(0xFF0E9F9A);

  /// Avatar and badge tints, in the order members are listed.
  static const people = [accent, danger, warning, info, success, teal];
}

ThemeData famliqTheme(Brightness brightness, {bool webFonts = true}) {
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
  // Inter is the handoff typeface; it downloads once and falls back to the system font offline.
  final baseText = webFonts ? GoogleFonts.interTextTheme(base.textTheme) : base.textTheme;
  final textTheme = baseText.apply(bodyColor: scheme.onSurface, displayColor: scheme.onSurface).copyWith(
        headlineLarge: baseText.headlineLarge?.copyWith(
            fontSize: 34, fontWeight: FontWeight.w700, letterSpacing: -0.9, color: scheme.onSurface),
        headlineMedium: baseText.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700, letterSpacing: -0.6, color: scheme.onSurface),
        headlineSmall: baseText.headlineSmall?.copyWith(
            fontWeight: FontWeight.w600, letterSpacing: -0.4, color: scheme.onSurface),
        titleLarge: baseText.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: scheme.onSurface),
        titleMedium: baseText.titleMedium?.copyWith(
            fontSize: 17, fontWeight: FontWeight.w600, letterSpacing: -0.2, color: scheme.onSurface),
      );
  // Buttons take their font from the text theme so they use Inter too.
  final buttonText = (textTheme.labelLarge ?? const TextStyle()).copyWith(fontSize: 16, fontWeight: FontWeight.w600);
  return base.copyWith(
    scaffoldBackgroundColor: dark ? FamliqColors.canvasDark : FamliqColors.canvas,
    textTheme: textTheme,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      centerTitle: true,
      titleTextStyle: textTheme.titleMedium,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surface,
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.outlineVariant)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.outlineVariant)),
      disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.outlineVariant)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(18), borderSide: BorderSide(color: scheme.primary, width: 1.5)),
    ),
    filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(
      minimumSize: const Size(64, 56),
      shape: pill,
      textStyle: buttonText,
    )),
    outlinedButtonTheme: OutlinedButtonThemeData(style: OutlinedButton.styleFrom(
      minimumSize: const Size(64, 52),
      shape: pill,
      side: BorderSide(color: scheme.outlineVariant),
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      textStyle: buttonText,
    )),
    textButtonTheme: TextButtonThemeData(style: TextButton.styleFrom(
      foregroundColor: dark ? FamliqColors.accentDark : FamliqColors.accentText,
      textStyle: buttonText,
    )),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant, thickness: 1, space: 1),
    chipTheme: base.chipTheme.copyWith(shape: pill),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: dark ? FamliqColors.surfaceDark : FamliqColors.canvas,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
      showDragHandle: true,
    ),
  );
}
