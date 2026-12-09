import 'package:material_ui/material_ui.dart';

abstract final class AppTheme {
  static const Color periwinkle = Color(0xFFA5B4FC);
  static const Color mint = Color(0xFF6EE7B7);
  static const Color background = Color(0xFF0F172A);

  static ThemeData get dark {
    const colorScheme = ColorScheme.dark(
      primary: periwinkle,
      secondary: mint,
      surface: background,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: background,
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        bodyLarge: TextStyle(color: Color(0xFFCBD5E1), height: 1.5),
      ),
    );
  }
}
