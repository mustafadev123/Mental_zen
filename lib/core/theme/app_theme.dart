import 'package:material_ui/material_ui.dart';

/// Dark-first theme from the proposal (Appendix A): background #0F1115,
/// surfaces #181B22 / #222632, periwinkle #8B9CFF and mint #6FD3C1, Inter.
/// Text colours keep at least 4.5:1 contrast on every surface.
abstract final class AppTheme {
  static const String fontFamily = 'Inter';

  static const Color background = Color(0xFF0F1115);
  static const Color surface = Color(0xFF181B22);
  static const Color surfaceHigh = Color(0xFF222632);
  static const Color outline = Color(0xFF2E3340);
  static const Color periwinkle = Color(0xFF8B9CFF);
  static const Color mint = Color(0xFF6FD3C1);
  static const Color primaryText = Color(0xFFF2F3F7);
  static const Color secondaryText = Color(0xFFA3A9B8);
  static const Color error = Color(0xFFF2777A);
  static const Color warning = Color(0xFFF2B36F);
  static const Color crisisSurface = Color(0xFF3A2326);

  static ThemeData get dark {
    const colorScheme = ColorScheme.dark(
      primary: periwinkle,
      onPrimary: background,
      primaryContainer: Color(0xFF2B3160),
      onPrimaryContainer: primaryText,
      secondary: mint,
      onSecondary: background,
      surface: surface,
      onSurface: primaryText,
      onSurfaceVariant: secondaryText,
      surfaceContainerHighest: surfaceHigh,
      outline: outline,
      error: error,
      onError: background,
    );

    final base = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      fontFamily: fontFamily,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
    );

    return base.copyWith(
      // The M3 default track is secondaryContainer (mint here), which made
      // an empty bar look full.
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        linearTrackColor: surfaceHigh,
      ),
      textTheme: base.textTheme
          .apply(bodyColor: primaryText, displayColor: primaryText)
          .copyWith(
            headlineMedium: const TextStyle(
              fontFamily: fontFamily,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.4,
              color: primaryText,
            ),
            headlineSmall: const TextStyle(
              fontFamily: fontFamily,
              fontWeight: FontWeight.w600,
              letterSpacing: -0.2,
              color: primaryText,
            ),
            bodyMedium: const TextStyle(
              fontFamily: fontFamily,
              color: primaryText,
              height: 1.45,
            ),
            bodySmall: const TextStyle(
              fontFamily: fontFamily,
              color: secondaryText,
              height: 1.4,
            ),
          ),
      appBarTheme: const AppBarTheme(
        backgroundColor: background,
        foregroundColor: primaryText,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          textStyle: const TextStyle(
            fontFamily: fontFamily,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          foregroundColor: primaryText,
          side: const BorderSide(color: outline),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: surfaceHigh,
        selectedColor: const Color(0xFF2B3160),
        side: BorderSide.none,
        labelStyle: const TextStyle(fontFamily: fontFamily, fontSize: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surfaceHigh,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: periwinkle, width: 1.5),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: error, width: 1.2),
        ),
      ),
      bottomSheetTheme: const BottomSheetThemeData(
        backgroundColor: surface,
        showDragHandle: true,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: surface,
        indicatorColor: periwinkle.withValues(alpha: 0.22),
        height: 68,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: surface,
        indicatorColor: periwinkle.withValues(alpha: 0.22),
      ),
      dividerTheme: const DividerThemeData(color: outline, thickness: 1),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: surfaceHigh,
        contentTextStyle: TextStyle(fontFamily: fontFamily, color: primaryText),
      ),
    );
  }

  static ThemeData get light {
    return ThemeData(
      useMaterial3: true,
      fontFamily: fontFamily,
      colorScheme: ColorScheme.fromSeed(
        seedColor: periwinkle,
        brightness: Brightness.light,
      ),
    );
  }
}
