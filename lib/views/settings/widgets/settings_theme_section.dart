import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/theme/app_palettes.dart';
import '../../../core/widgets/section_header.dart';
import '../../../data/services/theme_settings.dart';

/// UI выбора темы: две независимые оси —
/// режим яркости (system/light/dark) и палитра (системная/фиксированная).
class SettingsThemeSection extends StatelessWidget {
  const SettingsThemeSection({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<ThemeSettings>();
    final scheme = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader('Режим яркости'),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                value: ThemeMode.system,
                label: Text('Система'),
                icon: Icon(Icons.brightness_auto),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                label: Text('Светлая'),
                icon: Icon(Icons.light_mode),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                label: Text('Тёмная'),
                icon: Icon(Icons.dark_mode),
              ),
            ],
            selected: {settings.brightnessMode},
            onSelectionChanged: (s) => settings.setBrightnessMode(s.first),
          ),
        ),
        const SectionHeader('Цветовая схема'),
        _PaletteGrid(settings: settings),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
          child: Text(
            settings.paletteMode == PaletteMode.system
                ? 'Цвета берутся из системной темы (Material You). '
                      'Если система их не предоставляет — используется '
                      'первый цвет из набора.'
                : 'Используется выбранный акцентный цвет. '
                      'Системные цвета игнорируются.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _PaletteGrid extends StatelessWidget {
  const _PaletteGrid({required this.settings});

  final ThemeSettings settings;

  @override
  Widget build(BuildContext context) {
    final selectedId = settings.paletteMode == PaletteMode.fixed
        ? settings.paletteId
        : null;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          _PaletteSwatch(
            label: 'Авто',
            icon: Icons.auto_awesome,
            selected: settings.paletteMode == PaletteMode.system,
            onTap: () => settings.setPaletteMode(PaletteMode.system),
          ),
          for (final palette in AppPalettes.all)
            _PaletteSwatch(
              label: palette.label,
              color: palette.seed,
              selected: selectedId == palette.id,
              onTap: () {
                settings.setPaletteId(palette.id);
                settings.setPaletteMode(PaletteMode.fixed);
              },
            ),
        ],
      ),
    );
  }
}

class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({
    required this.label,
    required this.selected,
    required this.onTap,
    this.color,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: 76,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: color ?? scheme.surfaceContainerHighest,
                shape: BoxShape.circle,
                border: Border.all(
                  color: selected ? scheme.primary : scheme.outlineVariant,
                  width: selected ? 3 : 1,
                ),
              ),
              child: icon != null
                  ? Icon(icon, color: scheme.onSurfaceVariant)
                  : (selected && color != null
                        ? Icon(Icons.check, color: _onColor(color!))
                        : null),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Color _onColor(Color background) =>
      background.computeLuminance() > 0.5 ? Colors.black : Colors.white;
}
