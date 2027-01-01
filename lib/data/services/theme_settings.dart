import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ось 2 — способ выбора палитры:
/// [system] — «Авто» (Material You) из системных цветов;
/// [fixed]  — одна из фиксированных палитр приложения (см. [paletteId]).
enum PaletteMode { system, fixed }

/// Настройки оформления приложения. Две независимые оси:
/// 1. режим яркости [brightnessMode] (`system` / `light` / `dark`);
/// 2. палитра [paletteMode] (`system` / `fixed`) + выбранный [paletteId].
///
/// Персист — через [SharedPreferences], по образцу [DisplaySettings].
/// Ключи отдельные и не пересекаются с `barcode_*` из [DisplaySettings].
class ThemeSettings extends ChangeNotifier {
  static const _kBrightnessMode = 'theme_brightness_mode';
  static const _kPaletteMode = 'theme_palette_mode';
  static const _kPaletteId = 'theme_palette_id';

  /// Палитра по умолчанию — фирменный зелёный бренд (совпадает с
  /// seed-цветом `AppTheme` и первым элементом `AppPalettes.all`).
  static const String defaultPaletteId = 'green';

  ThemeMode _brightnessMode = ThemeMode.system;
  ThemeMode get brightnessMode => _brightnessMode;

  PaletteMode _paletteMode = PaletteMode.system;
  PaletteMode get paletteMode => _paletteMode;

  String _paletteId = defaultPaletteId;
  String get paletteId => _paletteId;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();

    final brightnessIndex =
        p.getInt(_kBrightnessMode) ?? ThemeMode.system.index;
    _brightnessMode = ThemeMode
        .values[brightnessIndex.clamp(0, ThemeMode.values.length - 1)];

    final paletteIndex = p.getInt(_kPaletteMode) ?? PaletteMode.system.index;
    _paletteMode = PaletteMode
        .values[paletteIndex.clamp(0, PaletteMode.values.length - 1)];

    _paletteId = p.getString(_kPaletteId) ?? defaultPaletteId;
    notifyListeners();
  }

  Future<void> setBrightnessMode(ThemeMode mode) async {
    if (_brightnessMode == mode) return;
    _brightnessMode = mode;
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kBrightnessMode, mode.index);
    notifyListeners();
  }

  Future<void> setPaletteMode(PaletteMode mode) async {
    if (_paletteMode == mode) return;
    _paletteMode = mode;
    final p = await SharedPreferences.getInstance();
    await p.setInt(_kPaletteMode, mode.index);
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
