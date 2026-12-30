import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const _seed = Color(0xFF8B5CF6);
  static Color _themeSeed(String name) => switch (name) {
    'blue' => const Color(0xFF3978D4),
    'green' => const Color(0xFF26865B),
    'red' => const Color(0xFFB64B55),
    'purple' => const Color(0xFF8B5CF6),
    _ => _seed,
  };
  static ThemeData lightFor(String name) => _build(Brightness.light, seed: _themeSeed(name));
  static ThemeData darkFor(String name) => _build(Brightness.dark, seed: _themeSeed(name));
  static ThemeData pureBlackFor(String name) => _build(Brightness.dark, pureBlack: true, seed: _themeSeed(name));

  static ThemeData get light => _build(Brightness.light);
  static ThemeData get dark => _build(Brightness.dark);
  static ThemeData get pureBlack => _build(Brightness.dark, pureBlack: true);

  static ThemeData _build(Brightness brightness, {bool pureBlack = false, Color? seed}) {
    final dark = brightness == Brightness.dark;
    final scheme = ColorScheme.fromSeed(seedColor: seed ?? _seed, brightness: brightness).copyWith(
      surface: dark ? (pureBlack ? const Color(0xFF000000) : const Color(0xFF15151D)) : const Color(0xFFF7F7FB),
      surfaceContainer: dark ? (pureBlack ? const Color(0xFF101010) : const Color(0xFF1D1D28)) : const Color(0xFFEEEEF5),
      surfaceContainerHigh: dark ? (pureBlack ? const Color(0xFF1A1A1A) : const Color(0xFF262633)) : const Color(0xFFE4E4EE),
    );
    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: dark ? (pureBlack ? Colors.black : const Color(0xFF101016)) : const Color(0xFFF4F4FA),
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
