import 'package:flutter/material.dart';

/// NJIT Pocket 视觉规范。
class AppTheme {
  const AppTheme._();

  static const Color brandNavy = Color(0xFF0B2B57);
  static const Color brandBlue = Color(0xFF14539E);
  static const Color brandAccent = Color(0xFF2F8FFF);

  static const Color lightBackground = Color(0xFFF4F6FB);
  static const Color darkBackground = Color(0xFF0C1016);
  static const Color darkSurface = Color(0xFF141A22);

  static const LinearGradient headerGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: <Color>[brandNavy, brandBlue],
  );

  static ThemeData get light => _build(Brightness.light);

  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final bool isDark = brightness == Brightness.dark;
    final ColorScheme scheme = ColorScheme.fromSeed(
      seedColor: brandBlue,
      brightness: brightness,
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: isDark ? darkBackground : lightBackground,
      appBarTheme: AppBarTheme(
        centerTitle: false,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        backgroundColor: isDark ? darkSurface : Colors.white,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withOpacity(0.45),
        thickness: 0.8,
        space: 16,
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// 卡片背景色。
  static Color cardColor(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark
          ? darkSurface
          : Colors.white;

  /// 卡片描边色。
  static Color borderColor(BuildContext context) =>
      Theme.of(context).colorScheme.outlineVariant.withOpacity(0.45);
}
