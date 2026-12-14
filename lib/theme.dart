// PulseSwipe design tokens + theme.
//
// Generated with the ui-ux-pro-max skill
// (design-system/pulseswipe/MASTER.md + tokens.json):
//   Primary  Breaking Red  #DC2626   (brand, selected nav, errors)
//   Accent   Link Blue     #1E40AF   (primary CTAs: share, publish, send)
//   Background #FEF2F2, Foreground ink #450A0A, Muted text #475569
//   Headings: Newsreader serif (Google Fonts)
//   Body:     Roboto (platform default)
//   Style:    Minimalism & Swiss — clean, spacious, geometric, essential
//   Spacing:  4 / 8 / 16 / 24 / 32 rhythm; Radius: 10–16; Shadows sm/md/lg
//   Dark mode mirrors the same tokens on deep-maroon surfaces.

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

class PulseColors {
  PulseColors._();

  static const Color primary = Color(0xFFDC2626);
  static const Color secondary = Color(0xFFEF4444);
  static const Color accent = Color(0xFF1E40AF);
  static const Color background = Color(0xFFFEF2F2);
  static const Color foreground = Color(0xFF450A0A);
  static const Color card = Colors.white;
  static const Color muted = Color(0xFFF0EDF1);
  static const Color mutedForeground = Color(0xFF475569);
  static const Color border = Color(0xFFFECACA);

  /// Body text neutral for comfortable long-form reading (adaptation of
  /// the ink foreground token, which is used for headings/brand).
  static const Color bodyText = Color(0xFF292524);

  // Dark-mode counterparts.
  static const Color backgroundDark = Color(0xFF160A0A);
  static const Color surfaceDark = Color(0xFF2A1212);
  static const Color foregroundDark = Color(0xFFF5ECEC);
  static const Color bodyTextDark = Color(0xFFE8D5D5);
  static const Color mutedForegroundDark = Color(0xFFC9A3A3);
  static const Color borderDark = Color(0xFF4A2323);
  static const Color mutedDark = Color(0xFF3A1D1D);
}

class PulseSpace {
  PulseSpace._();

  static const double xs = 4;
  static const double sm = 8;
  static const double md = 16;
  static const double lg = 24;
  static const double xl = 32;
}

class PulseTheme {
  PulseTheme._();

  static ThemeData data({Brightness brightness = Brightness.light}) {
    final isDark = brightness == Brightness.dark;
    final bg = isDark ? PulseColors.backgroundDark : PulseColors.background;
    final surface = isDark ? PulseColors.surfaceDark : PulseColors.card;
    final fg = isDark ? PulseColors.foregroundDark : PulseColors.foreground;
    final body = isDark ? PulseColors.bodyTextDark : PulseColors.bodyText;
    final mutedFg = isDark
        ? PulseColors.mutedForegroundDark
        : PulseColors.mutedForeground;
    final border = isDark ? PulseColors.borderDark : PulseColors.border;
    final inputBorder = isDark
        ? const Color(0xFF4A2323)
        : const Color(0xFFE2E8F0);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: PulseColors.primary,
        onPrimary: Colors.white,
        secondary: PulseColors.secondary,
        onSecondary: Colors.white,
        surface: surface,
        onSurface: fg,
        error: PulseColors.primary,
        onError: Colors.white,
        outline: border,
      ),
      textTheme: TextTheme(
        // Editorial serif headlines (Newsreader, loaded via google_fonts).
        headlineMedium: GoogleFonts.newsreader(
          fontSize: 23,
          fontWeight: FontWeight.w700,
          height: 1.18,
          color: fg,
          letterSpacing: -0.2,
        ),
        titleLarge: GoogleFonts.newsreader(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: fg,
        ),
        bodyLarge: TextStyle(fontSize: 15.5, height: 1.45, color: body),
        bodyMedium: TextStyle(fontSize: 14, height: 1.4, color: body),
        bodySmall: TextStyle(fontSize: 12.5, height: 1.35, color: mutedFg),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: mutedFg,
        ),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: bg,
        foregroundColor: fg,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: border.withValues(alpha: 0.55),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: PulseColors.primary);
          }
          return IconThemeData(color: mutedFg);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              color: PulseColors.primary,
              fontWeight: FontWeight.w700,
            );
          }
          return TextStyle(color: mutedFg);
        }),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PulseColors.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: fg,
          side: const BorderSide(color: PulseColors.primary, width: 1.5),
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        labelStyle: TextStyle(color: mutedFg),
        hintStyle: TextStyle(color: mutedFg),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: inputBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: BorderSide(color: inputBorder),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: PulseColors.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: PulseColors.primary, width: 2),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: PulseColors.primary, width: 2),
        ),
      ),
      dividerColor: border,
      cardTheme: CardThemeData(
        color: surface,
        elevation: 1,
        shadowColor: Colors.black.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      iconTheme: IconThemeData(color: fg),
    );
  }
}
