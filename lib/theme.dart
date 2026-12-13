// PulseSwipe design tokens + theme.
//
// Generated with the ui-ux-pro-max skill
// (design-system/pulseswipe/MASTER.md + tokens.json):
//   Primary  Breaking Red  #DC2626   (brand, selected nav, errors)
//   Accent   Link Blue     #1E40AF   (primary CTAs: share, publish, send)
//   Background #FEF2F2, Foreground ink #450A0A, Muted text #475569
//   Headings: Newsreader serif (Georgia/serif fallback in this prototype —
//             bundle the Newsreader TTFs later to match exactly)
//   Body:     Roboto (platform default)
//   Style:    Minimalism & Swiss — clean, spacious, geometric, essential
//   Spacing:  4 / 8 / 16 / 24 / 32 rhythm; Radius: 10–16; Shadows sm/md/lg

import 'package:flutter/material.dart';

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

  static ThemeData data() {
    const serifFallback = ['Georgia', 'serif'];

    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: PulseColors.background,
      colorScheme: const ColorScheme.light(
        primary: PulseColors.primary,
        onPrimary: Colors.white,
        secondary: PulseColors.secondary,
        onSecondary: Colors.white,
        surface: PulseColors.card,
        onSurface: PulseColors.foreground,
        error: PulseColors.primary,
        onError: Colors.white,
        outline: PulseColors.border,
      ),
      textTheme: const TextTheme(
        // Editorial serif headlines (Newsreader intent).
        headlineMedium: TextStyle(
          fontFamily: 'Georgia',
          fontFamilyFallback: serifFallback,
          fontSize: 23,
          fontWeight: FontWeight.w700,
          height: 1.18,
          color: PulseColors.foreground,
          letterSpacing: -0.2,
        ),
        titleLarge: TextStyle(
          fontFamily: 'Georgia',
          fontFamilyFallback: serifFallback,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: PulseColors.foreground,
        ),
        titleMedium: TextStyle(
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: PulseColors.foreground,
        ),
        bodyLarge: TextStyle(
          fontSize: 15.5,
          height: 1.45,
          color: PulseColors.bodyText,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          height: 1.4,
          color: PulseColors.bodyText,
        ),
        bodySmall: TextStyle(
          fontSize: 12.5,
          height: 1.35,
          color: PulseColors.mutedForeground,
        ),
        labelMedium: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: PulseColors.mutedForeground,
        ),
      ),
      appBarTheme: const AppBarTheme(
        backgroundColor: PulseColors.background,
        foregroundColor: PulseColors.foreground,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: PulseColors.card,
        indicatorColor: PulseColors.border.withValues(alpha: 0.55),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const IconThemeData(color: PulseColors.primary);
          }
          return const IconThemeData(color: PulseColors.mutedForeground);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return const TextStyle(
              color: PulseColors.primary,
              fontWeight: FontWeight.w700,
            );
          }
          return const TextStyle(color: PulseColors.mutedForeground);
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
          foregroundColor: PulseColors.foreground,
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
        fillColor: Colors.white,
        labelStyle: const TextStyle(color: PulseColors.mutedForeground),
        hintStyle: const TextStyle(color: PulseColors.mutedForeground),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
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
      dividerColor: PulseColors.border,
      cardTheme: CardThemeData(
        color: PulseColors.card,
        elevation: 1,
        shadowColor: Colors.black.withValues(alpha: 0.10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      iconTheme: const IconThemeData(color: PulseColors.foreground),
    );
  }
}
