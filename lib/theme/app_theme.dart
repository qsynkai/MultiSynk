import 'dart:ui' show FontFeature;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MultiSynk design system
//
// Concept: a calm control panel for a couple's money. Graphite ground with a cool
// petrol bias, flat surfaces with hairline edges (no gradients), the brand violet
// used sparingly as the accent, and green / amber / coral reserved for STATE
// (ok / attention / overdue). Money is set in a display face with tabular
// figures; dates read like wall-calendar tiles.
// ─────────────────────────────────────────────────────────────────────────────

class AppColors {
  // Brand accent (actions, selection, the free money). Never a status.
  static const Color primary = Color(0xFF8B7BFF);
  static const Color primaryLight = Color(0xFFB4A9FF);

  // Information (receivables, links). Not a status.
  static const Color accent = Color(0xFF52C6DB);

  // Status — always paired with an icon or a label.
  static const Color success = Color(0xFF4CC38A);
  static const Color warning = Color(0xFFF0B44C);
  static const Color danger = Color(0xFFF0716A);

  // Neutrals: graphite with a slight petrol bias.
  static const Color background = Color(0xFF0D1114);
  static const Color surface = Color(0xFF151B1F);
  static const Color surfaceLight = Color(0xFF1D252A);
  static const Color surfaceBorder = Color(0xFF27323A);
  static const Color textPrimary = Color(0xFFECF1F3);
  static const Color textSecondary = Color(0xFF9BA8AE);
  static const Color textMuted = Color(0xFF63727A);

  // Month meter segments (money flow, not status).
  static const Color spent = Color(0xFFC77D74);
  static const Color committed = Color(0xFFD9A55A);
  static const Color reserve = Color(0xFF4CC38A);

  static const Color merivaColor = Color(0xFF3D4650);
  static const Color fiorioColor = Color(0xFFD8DEE2);
}

/// Spacing and radius scale. Top-level panels use [panel]; inner elements stay flat.
class AppSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double gutter = 20;
}

class AppRadius {
  static const double chip = 999;
  static const double tile = 10;
  static const double control = 12;
  static const double panel = 18;
}

/// Type roles. Display (Sora) for money and screen titles; Manrope for everything else.
class AppText {
  static const _tabular = [FontFeature.tabularFigures()];

  static TextStyle money(double size, {Color color = AppColors.textPrimary, FontWeight weight = FontWeight.w600}) =>
      GoogleFonts.sora(fontSize: size, fontWeight: weight, color: color, height: 1.05, letterSpacing: -0.5,
          fontFeatures: _tabular);

  static TextStyle title({double size = 22, Color color = AppColors.textPrimary}) =>
      GoogleFonts.sora(fontSize: size, fontWeight: FontWeight.w600, color: color, letterSpacing: -0.3);

  static TextStyle section({Color color = AppColors.textPrimary}) =>
      GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w700, color: color);

  static TextStyle body({double size = 13, Color color = AppColors.textSecondary, FontWeight weight = FontWeight.w500}) =>
      GoogleFonts.manrope(fontSize: size, fontWeight: weight, color: color, height: 1.35);

  /// Small uppercase label with tracking (eyebrows, stat labels).
  static TextStyle label({Color color = AppColors.textMuted, double size = 10.5}) =>
      GoogleFonts.manrope(fontSize: size, fontWeight: FontWeight.w700, color: color, letterSpacing: 0.9);

  /// Figures inside running text or tables.
  static TextStyle figure({double size = 13, Color color = AppColors.textPrimary, FontWeight weight = FontWeight.w700}) =>
      GoogleFonts.manrope(fontSize: size, fontWeight: weight, color: color, fontFeatures: _tabular);
}

ThemeData buildTheme() {
  final base = ThemeData.dark();
  final text = GoogleFonts.manropeTextTheme(base.textTheme);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: const ColorScheme.dark(
      primary: AppColors.primary,
      secondary: AppColors.accent,
      surface: AppColors.surface,
      error: AppColors.danger,
    ),
    textTheme: text.copyWith(
      displayLarge: AppText.money(32),
      headlineMedium: AppText.title(),
      titleLarge: AppText.title(size: 18),
      titleMedium: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
      bodyLarge: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.textPrimary),
      bodyMedium: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.textSecondary),
      labelSmall: AppText.label(),
    ),
    cardTheme: CardThemeData(
      color: AppColors.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.panel),
        side: const BorderSide(color: AppColors.surfaceBorder, width: 1),
      ),
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: AppColors.background,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: AppText.title(size: 18),
      iconTheme: const IconThemeData(color: AppColors.textPrimary),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      modalBackgroundColor: AppColors.surface,
      // Sheets lay out their own top padding (and the AI sheet is transparent): no auto handle.
      showDragHandle: false,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.panel),
        side: const BorderSide(color: AppColors.surfaceBorder),
      ),
      titleTextStyle: AppText.title(size: 17),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfaceLight,
      contentTextStyle: AppText.body(color: AppColors.textPrimary),
      actionTextColor: AppColors.primaryLight,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.control)),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: AppColors.surfaceLight,
      selectedColor: AppColors.primary.withOpacity(0.22),
      side: const BorderSide(color: AppColors.surfaceBorder),
      labelStyle: AppText.figure(size: 13, color: AppColors.textPrimary, weight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.chip)),
    ),
    bottomNavigationBarTheme: const BottomNavigationBarThemeData(
      backgroundColor: AppColors.surface,
      selectedItemColor: AppColors.primary,
      unselectedItemColor: AppColors.textMuted,
      type: BottomNavigationBarType.fixed,
      elevation: 0,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceLight,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: const BorderSide(color: AppColors.surfaceBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: const BorderSide(color: AppColors.surfaceBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
      labelStyle: const TextStyle(color: AppColors.textSecondary),
      hintStyle: const TextStyle(color: AppColors.textMuted),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.primary,
        foregroundColor: const Color(0xFF0D1114),
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.control)),
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
        textStyle: GoogleFonts.manrope(fontSize: 15, fontWeight: FontWeight.w800),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: AppColors.primaryLight,
        textStyle: GoogleFonts.manrope(fontSize: 14, fontWeight: FontWeight.w700),
      ),
    ),
    // Tight label padding so 3 tabs fit at 360dp ("Lançamentos" was clipped).
    tabBarTheme: TabBarThemeData(
      labelPadding: const EdgeInsets.symmetric(horizontal: 6),
      labelStyle: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w700),
      unselectedLabelStyle: GoogleFonts.manrope(fontSize: 13, fontWeight: FontWeight.w600),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.surfaceBorder,
      thickness: 1,
      space: 1,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: AppColors.primary),
  );
}
