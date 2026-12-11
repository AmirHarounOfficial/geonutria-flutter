import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../config/app_themes.dart';
import '../localization/web_t.dart';
import '../settings/settings_cubit.dart';

/// Port of web `ThemePicker` / `ThemeGrid`: themes grouped by mode, each tile
/// previews `[canvas, ink, accent, leaf]`.
class ThemeGrid extends StatelessWidget {
  const ThemeGrid({super.key, this.columns = 4});
  final int columns;

  @override
  Widget build(BuildContext context) {
    final current = context.select<SettingsCubit, String>((c) => c.state.themeId);
    Widget group(bool dark) {
      final items = appPalettes.where((p) => p.dark == dark).toList();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              dark ? context.l('Dark themes', 'ثيمات داكنة') : context.l('Light themes', 'ثيمات فاتحة'),
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
            ),
          ),
          GridView.count(
            crossAxisCount: columns,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: 0.95,
            children: [
              for (final p in items)
                _ThemeTile(
                  palette: p,
                  selected: p.id == current,
                  onTap: () => context.read<SettingsCubit>().setTheme(p.id),
                ),
            ],
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [group(false), group(true)],
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({required this.palette, required this.selected, required this.onTap});
  final AppPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = palette.swatch;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? context.palette.accent : Theme.of(context).colorScheme.outlineVariant,
            width: selected ? 2.5 : 1,
          ),
        ),
        padding: const EdgeInsets.all(6),
        child: Column(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(color: s[0], borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.all(6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(height: 8, decoration: BoxDecoration(color: s[1], borderRadius: BorderRadius.circular(4))),
                    const Spacer(),
                    Row(
                      children: [
                        Expanded(child: Container(height: 10, decoration: BoxDecoration(color: s[2], borderRadius: BorderRadius.circular(4)))),
                        const SizedBox(width: 4),
                        Expanded(child: Container(height: 10, decoration: BoxDecoration(color: s[3], borderRadius: BorderRadius.circular(4)))),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(palette.name(context.isArabic),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }
}

/// Light/Dark segmented control (jumps to the last theme used in that mode).
class ThemeModeSwitch extends StatelessWidget {
  const ThemeModeSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = context.select<SettingsCubit, bool>((c) => c.state.isDark);
    return SegmentedButton<bool>(
      segments: [
        ButtonSegment(value: false, icon: const Icon(Icons.light_mode_outlined), label: Text(context.l('Light', 'نهاري'))),
        ButtonSegment(value: true, icon: const Icon(Icons.dark_mode_outlined), label: Text(context.l('Dark', 'ليلي'))),
      ],
      selected: {dark},
      onSelectionChanged: (s) => context.read<SettingsCubit>().setMode(s.first),
    );
  }
}

/// Popover equivalent: a sheet with the mode switch and the theme grid.
Future<void> showThemePicker(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(ctx.l('Theme', 'المظهر'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 12),
            const ThemeModeSwitch(),
            const SizedBox(height: 8),
            const ThemeGrid(),
          ],
        ),
      ),
    ),
  );
}
