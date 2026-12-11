import 'package:flutter/material.dart';

/// The 8 web themes (`theme/themes.js` + `index.css` `--gn-*` variables).
/// Theme ids are validated by the server (`ui_theme` on `/profile/update`).
class AppPalette {
  const AppPalette({
    required this.id,
    required this.dark,
    required this.nameAr,
    required this.nameEn,
    required this.swatch,
    required this.sand,
    required this.ink,
    required this.accent,
    required this.accentStrong,
    required this.accentSoft,
    required this.leaf,
    required this.leafStrong,
    required this.leafSoft,
    required this.night,
    required this.panel,
    required this.deep,
  });

  final String id;
  final bool dark;
  final String nameAr;
  final String nameEn;

  /// `[canvas, ink, accent, leaf]` preview colours.
  final List<Color> swatch;
  final Color sand;
  final Color ink;
  final Color accent;
  final Color accentStrong;
  final Color accentSoft;
  final Color leaf;
  final Color leafStrong;
  final Color leafSoft;
  final Color night;
  final Color panel;
  final Color deep;

  String name(bool ar) => ar ? nameAr : nameEn;
}

const List<AppPalette> appPalettes = [
  AppPalette(
    id: 'sand', dark: false, nameAr: 'رملي كلاسيك', nameEn: 'Classic Sand',
    swatch: [Color(0xFFF4EFEA), Color(0xFF1B263B), Color(0xFFC47A2C), Color(0xFF6B8F71)],
    sand: Color.fromARGB(255, 244, 239, 234), ink: Color.fromARGB(255, 27, 38, 59),
    accent: Color.fromARGB(255, 196, 122, 44), accentStrong: Color.fromARGB(255, 163, 99, 34),
    accentSoft: Color.fromARGB(255, 224, 164, 94), leaf: Color.fromARGB(255, 107, 143, 113),
    leafStrong: Color.fromARGB(255, 82, 112, 86), leafSoft: Color.fromARGB(255, 156, 194, 162),
    night: Color.fromARGB(255, 10, 15, 30), panel: Color.fromARGB(255, 22, 32, 48),
    deep: Color.fromARGB(255, 15, 24, 41),
  ),
  AppPalette(
    id: 'meadow', dark: false, nameAr: 'أخضر المروج', nameEn: 'Meadow',
    swatch: [Color(0xFFECF4EE), Color(0xFF163828), Color(0xFF2F855A), Color(0xFF6E8E42)],
    sand: Color.fromARGB(255, 236, 244, 238), ink: Color.fromARGB(255, 22, 56, 40),
    accent: Color.fromARGB(255, 47, 133, 90), accentStrong: Color.fromARGB(255, 39, 103, 73),
    accentSoft: Color.fromARGB(255, 104, 178, 134), leaf: Color.fromARGB(255, 110, 142, 66),
    leafStrong: Color.fromARGB(255, 95, 122, 56), leafSoft: Color.fromARGB(255, 176, 204, 132),
    night: Color.fromARGB(255, 7, 17, 12), panel: Color.fromARGB(255, 16, 34, 25),
    deep: Color.fromARGB(255, 11, 26, 19),
  ),
  AppPalette(
    id: 'sky', dark: false, nameAr: 'سماوي', nameEn: 'Sky',
    swatch: [Color(0xFFEDF3F9), Color(0xFF14304F), Color(0xFF2B6CB0), Color(0xFF3E8E7E)],
    sand: Color.fromARGB(255, 237, 243, 249), ink: Color.fromARGB(255, 20, 48, 79),
    accent: Color.fromARGB(255, 43, 108, 176), accentStrong: Color.fromARGB(255, 33, 83, 135),
    accentSoft: Color.fromARGB(255, 99, 160, 222), leaf: Color.fromARGB(255, 62, 142, 126),
    leafStrong: Color.fromARGB(255, 47, 111, 98), leafSoft: Color.fromARGB(255, 143, 199, 186),
    night: Color.fromARGB(255, 4, 18, 29), panel: Color.fromARGB(255, 11, 34, 51),
    deep: Color.fromARGB(255, 8, 26, 40),
  ),
  AppPalette(
    id: 'clay', dark: false, nameAr: 'طيني دافئ', nameEn: 'Terracotta',
    swatch: [Color(0xFFF8EFE8), Color(0xFF3B2A22), Color(0xFFB4532F), Color(0xFF7C8C4E)],
    sand: Color.fromARGB(255, 248, 239, 232), ink: Color.fromARGB(255, 59, 42, 34),
    accent: Color.fromARGB(255, 180, 83, 47), accentStrong: Color.fromARGB(255, 147, 66, 31),
    accentSoft: Color.fromARGB(255, 222, 140, 104), leaf: Color.fromARGB(255, 124, 140, 78),
    leafStrong: Color.fromARGB(255, 98, 112, 60), leafSoft: Color.fromARGB(255, 183, 196, 140),
    night: Color.fromARGB(255, 22, 14, 10), panel: Color.fromARGB(255, 36, 25, 19),
    deep: Color.fromARGB(255, 29, 19, 14),
  ),
  AppPalette(
    id: 'midnight', dark: true, nameAr: 'كحلي ليلي', nameEn: 'Midnight',
    swatch: [Color(0xFF0A0F1E), Color(0xFF1B263B), Color(0xFFC47A2C), Color(0xFF6B8F71)],
    sand: Color.fromARGB(255, 244, 239, 234), ink: Color.fromARGB(255, 27, 38, 59),
    accent: Color.fromARGB(255, 196, 122, 44), accentStrong: Color.fromARGB(255, 163, 99, 34),
    accentSoft: Color.fromARGB(255, 224, 164, 94), leaf: Color.fromARGB(255, 107, 143, 113),
    leafStrong: Color.fromARGB(255, 82, 112, 86), leafSoft: Color.fromARGB(255, 156, 194, 162),
    night: Color.fromARGB(255, 10, 15, 30), panel: Color.fromARGB(255, 22, 32, 48),
    deep: Color.fromARGB(255, 15, 24, 41),
  ),
  AppPalette(
    id: 'forest', dark: true, nameAr: 'غابة', nameEn: 'Forest',
    swatch: [Color(0xFF07110C), Color(0xFF173024), Color(0xFF2F9466), Color(0xFF5E8C3E)],
    sand: Color.fromARGB(255, 234, 243, 236), ink: Color.fromARGB(255, 23, 48, 36),
    accent: Color.fromARGB(255, 47, 148, 102), accentStrong: Color.fromARGB(255, 36, 118, 79),
    accentSoft: Color.fromARGB(255, 111, 196, 150), leaf: Color.fromARGB(255, 94, 140, 62),
    leafStrong: Color.fromARGB(255, 74, 112, 48), leafSoft: Color.fromARGB(255, 186, 214, 158),
    night: Color.fromARGB(255, 7, 17, 12), panel: Color.fromARGB(255, 16, 34, 25),
    deep: Color.fromARGB(255, 11, 26, 19),
  ),
  AppPalette(
    id: 'graphite', dark: true, nameAr: 'جرافيت', nameEn: 'Graphite',
    swatch: [Color(0xFF0E0F11), Color(0xFF202226), Color(0xFFD9652B), Color(0xFF5F8F6A)],
    sand: Color.fromARGB(255, 238, 238, 238), ink: Color.fromARGB(255, 32, 34, 38),
    accent: Color.fromARGB(255, 217, 101, 43), accentStrong: Color.fromARGB(255, 180, 81, 31),
    accentSoft: Color.fromARGB(255, 240, 150, 100), leaf: Color.fromARGB(255, 95, 143, 106),
    leafStrong: Color.fromARGB(255, 74, 114, 83), leafSoft: Color.fromARGB(255, 168, 204, 174),
    night: Color.fromARGB(255, 14, 15, 17), panel: Color.fromARGB(255, 24, 25, 28),
    deep: Color.fromARGB(255, 19, 20, 23),
  ),
  AppPalette(
    id: 'ocean', dark: true, nameAr: 'محيط عميق', nameEn: 'Deep Ocean',
    swatch: [Color(0xFF04121D), Color(0xFF0F2D42), Color(0xFF1D8AB3), Color(0xFF2F8C78)],
    sand: Color.fromARGB(255, 230, 242, 247), ink: Color.fromARGB(255, 15, 45, 66),
    accent: Color.fromARGB(255, 29, 138, 179), accentStrong: Color.fromARGB(255, 22, 110, 143),
    accentSoft: Color.fromARGB(255, 102, 190, 222), leaf: Color.fromARGB(255, 47, 140, 120),
    leafStrong: Color.fromARGB(255, 35, 110, 94), leafSoft: Color.fromARGB(255, 140, 210, 192),
    night: Color.fromARGB(255, 4, 18, 29), panel: Color.fromARGB(255, 11, 34, 51),
    deep: Color.fromARGB(255, 8, 26, 40),
  ),
];

/// Defaults: `{light: 'sand', dark: 'midnight'}`.
const String defaultLightTheme = 'sand';
const String defaultDarkTheme = 'midnight';

AppPalette paletteById(String? id) =>
    appPalettes.firstWhere((p) => p.id == id, orElse: () => appPalettes.first);

bool isValidThemeId(String? id) => appPalettes.any((p) => p.id == id);

/// Lets widgets reach the non-Material brand colours (leaf, accentSoft…).
class GnColors extends ThemeExtension<GnColors> {
  const GnColors(this.palette);
  final AppPalette palette;

  @override
  GnColors copyWith({AppPalette? palette}) => GnColors(palette ?? this.palette);

  @override
  GnColors lerp(ThemeExtension<GnColors>? other, double t) =>
      other is GnColors && t > 0.5 ? other : this;
}

extension GnColorsX on BuildContext {
  AppPalette get palette =>
      Theme.of(this).extension<GnColors>()?.palette ?? appPalettes.first;
}
