import 'package:flutter/material.dart';

import 'app_themes.dart';

/// Material themes built from the web palettes ([appPalettes]).
class AppTheme {
  AppTheme._();

  static ThemeData light([String id = defaultLightTheme]) {
    final p = paletteById(id).dark ? paletteById(defaultLightTheme) : paletteById(id);
    final scheme = ColorScheme.fromSeed(
      seedColor: p.accent,
      primary: p.accent,
      secondary: p.leaf,
      brightness: Brightness.light,
    ).copyWith(onSurface: p.ink, surface: Colors.white);
    return _base(scheme, p.sand, Colors.white, p);
  }

  static ThemeData dark([String id = defaultDarkTheme]) {
    final p = paletteById(id).dark ? paletteById(id) : paletteById(defaultDarkTheme);
    final scheme = ColorScheme.fromSeed(
      seedColor: p.accent,
      primary: p.accent,
      secondary: p.leaf,
      brightness: Brightness.dark,
    ).copyWith(surface: p.panel);
    return _base(scheme, p.night, p.panel, p);
  }

  static ThemeData _base(ColorScheme scheme, Color bg, Color surface, AppPalette p) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: bg,
      extensions: [GnColors(p)],
      appBarTheme: AppBarTheme(
        backgroundColor: surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        centerTitle: false,
      ),
      cardTheme: CardThemeData(
        color: surface,
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        clipBehavior: Clip.antiAlias,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: scheme.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: p.accent, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: p.accent,
          foregroundColor: Colors.white,
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size.fromHeight(52),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
