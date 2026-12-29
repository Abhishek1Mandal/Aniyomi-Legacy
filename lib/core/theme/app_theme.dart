import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const _seed = Color(0xFF8B5CF6);

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: _seed, brightness: brightness).copyWith(
      surface: dark ? const Color(0xFF15151D) : const Color(0xFFF7F7FB),
      surfaceContainer: dark ? const Color(0xFF1D1D28) : const Color(0xFFEEEEF5),
      surfaceContainerHigh: dark ? const Color(0xFF262633) : const Color(0xFFE4E4EE),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? const Color(0xFF101016) : const Color(0xFFF4F4FA),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainer,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: dark ? const Color(0xFF101016) : const Color(0xFFF4F4FA),
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
