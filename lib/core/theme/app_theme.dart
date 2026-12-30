import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const Map<String, Color> seeds = {
    'default': Color(0xFF6750A4),
    'monet': Color(0xFF526B5D),
    'cloudflare': Color(0xFFF38020),
    'cottoncandy': Color(0xFFE78FB3),
    'doom': Color(0xFFB51D2C),
    'green_apple': Color(0xFF4D8A45),
    'lavender': Color(0xFF8B78C6),
    'matrix': Color(0xFF00A86B),
    'midnight_dusk': Color(0xFF5966A8),
    'mocha': Color(0xFF9A7058),
    'sapphire': Color(0xFF1769AA),
    'nord': Color(0xFF5E81AC),
    'strawberry_daiquiri': Color(0xFFD94F70),
    'tako': Color(0xFF9B6BB3),
    'teal_turquoise': Color(0xFF159A9C),
    'tidal_wave': Color(0xFF267F9E),
    'yinyang': Color(0xFF555555),
    'yotsuba': Color(0xFF4C9A55),
    'monochrome': Color(0xFF666666),
  };

  static Color seedFor(String name) => seeds[name] ?? seeds['default']!;
  static ThemeData get light => lightFor('default');
  static ThemeData get dark => darkFor('default');
  static ThemeData get pureBlack => pureBlackFor('default');

  static ThemeData lightFor(String name) => _build(Brightness.light, seed: seedFor(name));
  static ThemeData darkFor(String name) => _build(Brightness.dark, seed: seedFor(name));
  static ThemeData pureBlackFor(String name) => _build(Brightness.dark, pureBlack: true, seed: seedFor(name));

  static ThemeData _build(Brightness brightness, {bool pureBlack = false, required Color seed}) {
    final dark = brightness == Brightness.dark;
    final base = ColorScheme.fromSeed(seedColor: seed, brightness: brightness);
    final scheme = base.copyWith(
      surface: dark ? (pureBlack ? Colors.black : const Color(0xFF15151D)) : const Color(0xFFF7F7FB),
      surfaceContainer: dark ? (pureBlack ? const Color(0xFF000000) : const Color(0xFF1D1D28)) : const Color(0xFFEEEEF5),
      surfaceContainerHigh: dark ? (pureBlack ? const Color(0xFF000000) : const Color(0xFF262633)) : const Color(0xFFE4E4EE),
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
        backgroundColor: dark ? (pureBlack ? Colors.black : const Color(0xFF101016)) : const Color(0xFFF4F4FA),
        surfaceTintColor: Colors.transparent,
      ),
    );
  }
}
