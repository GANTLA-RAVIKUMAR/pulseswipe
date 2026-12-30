// PulseSwipe design tokens + theme.
//
// Generated with the ui-ux-pro-max skill
// (design-system/pulseswipe/MASTER.md + tokens.json):
//   Primary  Breaking Red  #DC2626   (brand mark, errors — used sparingly)
//   Accent   Link Blue     #1E40AF   (primary CTAs only: share, publish, send)
//   Neutrals (stone): Background #FAFAF9, Ink #1C1917, Muted text #78716C,
//   Border #E7E5E4 — colour stays out of the way of the text.
//   Headings: Newsreader serif (Google Fonts), semibold
//   Body/UI:  Inter (Google Fonts)
//   Style:    Minimalism & Swiss — clean, spacious, geometric, essential
//   Spacing:  4 / 8 / 16 / 24 / 32 rhythm; Radius: 10–16; Shadows sm/md/lg
//   Dark mode mirrors the same tokens on neutral stone surfaces.

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'language_fonts.dart';

class PulseColors {
  PulseColors._();

  static const Color primary = Color(0xFFDC2626);
  static const Color secondary = Color(0xFFEF4444);
  static const Color accent = Color(0xFF1E40AF);
  static const Color background = Color(0xFFFAFAF9);
  static const Color foreground = Color(0xFF1C1917);
  static const Color card = Colors.white;
  static const Color muted = Color(0xFFF5F5F4);
  static const Color mutedForeground = Color(0xFF78716C);
  static const Color border = Color(0xFFE7E5E4);

  /// Body text neutral for comfortable long-form reading (adaptation of
  /// the ink foreground token, which is used for headings/brand).
  static const Color bodyText = Color(0xFF292524);

  // Dark-mode counterparts.
  static const Color backgroundDark = Color(0xFF0C0A09);
  static const Color surfaceDark = Color(0xFF1C1917);
  static const Color foregroundDark = Color(0xFFF5F5F4);
  static const Color bodyTextDark = Color(0xFFE7E5E4);
  static const Color mutedForegroundDark = Color(0xFFA8A29E);
  static const Color borderDark = Color(0xFF292524);
  static const Color mutedDark = Color(0xFF292524);
}

const String _prefThemeMode = 'pulseswipe_theme_mode';

/// App-wide theme mode: Day (light) or Night (dark) only — no System.
/// Switched by the small sun/moon button in the top-right corner and
/// persisted locally via SharedPreferences.
final ValueNotifier<ThemeMode> themeModeNotifier = ValueNotifier<ThemeMode>(
  ThemeMode.light,
);

/// Loads the persisted Day/Night preference at startup.
Future<void> loadThemeMode() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_prefThemeMode);
    if (saved == 'dark') {
      themeModeNotifier.value = ThemeMode.dark;
    } else if (saved == 'light') {
      themeModeNotifier.value = ThemeMode.light;
    }
  } catch (_) {}
}

/// Switches and persists Day/Night mode.
void setThemeMode(ThemeMode mode) {
  final normalized = mode == ThemeMode.dark ? ThemeMode.dark : ThemeMode.light;
  themeModeNotifier.value = normalized;
  unawaited(() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefThemeMode,
        normalized == ThemeMode.dark ? 'dark' : 'light',
      );
    } catch (_) {}
  }());
}

/// Small sun/moon switch for the top-right corner of app bars.
/// [color] overrides the icon colour (feed top bar sits over artwork).
class ThemeToggleIconButton extends StatelessWidget {
  const ThemeToggleIconButton({super.key, this.color});

  final Color? color;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, mode, _) {
        final isNight = mode == ThemeMode.dark;
        final iconColor = color ?? Theme.of(context).textTheme.bodyLarge!.color;
        return IconButton(
          tooltip: isNight ? 'Switch to day mode' : 'Switch to night mode',
          onPressed: () =>
              setThemeMode(isNight ? ThemeMode.light : ThemeMode.dark),
          style: IconButton.styleFrom(
            minimumSize: const Size(40, 40),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            transitionBuilder: (child, animation) => ScaleTransition(
              scale: animation,
              child: FadeTransition(opacity: animation, child: child),
            ),
            child: Icon(
              isNight ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
              key: ValueKey(isNight),
              size: 21,
              color: iconColor,
            ),
          ),
        );
      },
    );
  }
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

  /// Phone status and navigation bars in the colour of the app's bottom bar.
  /// The installed web app paints both from `statusBarColor`.
  static SystemUiOverlayStyle systemBars(Brightness brightness) {
    final isDark = brightness == Brightness.dark;
    final color = isDark ? PulseColors.surfaceDark : PulseColors.card;
    final icons = isDark ? Brightness.light : Brightness.dark;
    return SystemUiOverlayStyle(
      statusBarColor: color,
      statusBarBrightness: brightness,
      statusBarIconBrightness: icons,
      systemNavigationBarColor: color,
      systemNavigationBarIconBrightness: icons,
    );
  }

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
        ? const Color(0xFF44403C)
        : const Color(0xFFE7E5E4);

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      fontFamily: 'Inter',
      fontFamilyFallback: sansFallback,
      scaffoldBackgroundColor: bg,
      colorScheme: ColorScheme(
        brightness: brightness,
        primary: PulseColors.primary,
        onPrimary: Colors.white,
        secondary: PulseColors.secondary,
        onSecondary: Colors.white,
        surface: surface,
        onSurface: fg,
        onSurfaceVariant: mutedFg,
        surfaceContainerHighest: isDark
            ? PulseColors.mutedDark
            : PulseColors.muted,
        error: PulseColors.primary,
        onError: Colors.white,
        outline: border,
        outlineVariant: border,
      ),
      textTheme: TextTheme(
        // Editorial serif headlines (Newsreader, semibold — quieter than
        // bold) + Inter for all UI/body text (Google Fonts).
        headlineMedium: TextStyle(
          fontFamily: 'Newsreader',
          fontFamilyFallback: serifFallback,
          fontSize: 22,
          fontWeight: FontWeight.w600,
          height: 1.25,
          color: fg,
          letterSpacing: -0.3,
        ),
        titleLarge: TextStyle(
          fontFamily: 'Newsreader',
          fontFamilyFallback: serifFallback,
          fontSize: 20,
          fontWeight: FontWeight.w600,
          height: 1.2,
          color: fg,
          letterSpacing: -0.2,
        ),
        titleMedium: TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: sansFallback,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: fg,
          letterSpacing: -0.1,
        ),
        bodyLarge: TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: sansFallback,
          fontSize: 15.5,
          height: 1.45,
          letterSpacing: 0,
          color: body,
        ),
        bodyMedium: TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: sansFallback,
          fontSize: 14,
          height: 1.45,
          letterSpacing: 0,
          color: body,
        ),
        bodySmall: TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: sansFallback,
          fontSize: 12.5,
          height: 1.4,
          letterSpacing: 0,
          color: mutedFg,
        ),
        labelMedium: TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: sansFallback,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.9,
          color: mutedFg,
        ),
      ),
      appBarTheme: AppBarTheme(
        systemOverlayStyle: systemBars(brightness),
        backgroundColor: bg,
        foregroundColor: fg,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: sansFallback,
          fontSize: 17,
          fontWeight: FontWeight.w600,
          color: fg,
          letterSpacing: -0.1,
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: border.withValues(alpha: 0.55),
        iconTheme: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return IconThemeData(color: fg);
          }
          return IconThemeData(color: mutedFg);
        }),
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) {
            return TextStyle(color: fg, fontWeight: FontWeight.w600);
          }
          return TextStyle(color: mutedFg);
        }),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
        labelStyle: TextStyle(
          fontFamily: 'Inter',
          fontFamilyFallback: sansFallback,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
          color: body,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: PulseColors.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontFamilyFallback: sansFallback,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: fg,
          side: BorderSide(color: border),
          minimumSize: const Size(48, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontFamilyFallback: sansFallback,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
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
          borderSide: BorderSide(color: fg, width: 1.5),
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
        shadowColor: Colors.black.withValues(alpha: 0.06),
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
