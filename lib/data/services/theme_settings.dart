import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/theme/app_palettes.dart';

/// Настройки оформления приложения. Две независимые оси:
/// 1. режим яркости [themeMode] (`system` / `light` / `dark`);
/// 2. акцентный seed-цвет [paletteId] — id из [AppPalettes.all].
///
/// Персист — через [SharedPreferences].
/// Ключи отдельные и не пересекаются с `barcode_*` из [DisplaySettings].
class ThemeSettings extends ChangeNotifier {
  static const _kThemeMode = 'theme_brightness_mode';
  static const _kPaletteId = 'theme_palette_id';

  ThemeMode _themeMode = ThemeMode.system;
  ThemeMode get themeMode => _themeMode;

  String _paletteId = AppPalettes.defaultId;
  String get paletteId => _paletteId;

  /// Удобный геттер: seed-цвет выбранной палитры.
  Color get seedColor => AppPalettes.byId(_paletteId).seed;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();

    final modeIndex = p.getInt(_kThemeMode) ?? ThemeMode.system.index;
    _themeMode =
        ThemeMode.values[modeIndex.clamp(0, ThemeMode.values.length - 1)];

    _paletteId = p.getString(_kPaletteId) ?? AppPalettes.defaultId;
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    if (_themeMode == mode) return;
    _themeMode = mode;
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kThemeMode, mode.index);
    notifyListeners();
  }

  Future<void> setPaletteId(String id) async {
    if (id.isEmpty || _paletteId == id) return;
    _paletteId = id;
    final p = await SharedPreferences.getInstance();
    await p.setString(_kPaletteId, id);
    notifyListeners();
  }
}
