import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storcard_client/data/services/theme_settings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('Загружает дефолтные настройки', () async {
    final settings = ThemeSettings();
    await settings.load();

    expect(settings.brightnessMode, ThemeMode.system);
    expect(settings.paletteMode, PaletteMode.system);
    expect(settings.paletteId, ThemeSettings.defaultPaletteId);
  });

  test('Сохраняет и загружает режим яркости', () async {
    final settings = ThemeSettings();
    await settings.setBrightnessMode(ThemeMode.dark);

    // Новый инстанс — симуляция перезапуска.
    final settings2 = ThemeSettings();
    await settings2.load();

    expect(settings2.brightnessMode, ThemeMode.dark);
  });

  test('Сохраняет и загружает палитру', () async {
    final settings = ThemeSettings();
    await settings.setPaletteId('blue');
    await settings.setPaletteMode(PaletteMode.fixed);

    final settings2 = ThemeSettings();
    await settings2.load();

    expect(settings2.paletteId, 'blue');
    expect(settings2.paletteMode, PaletteMode.fixed);
  });

  test('Сеттеры не уведомляют при отсутствии изменений', () async {
    final settings = ThemeSettings();
    await settings.load();

    var notifications = 0;
    settings.addListener(() => notifications++);

    await settings.setBrightnessMode(ThemeMode.system); // без изменений
    await settings.setPaletteMode(PaletteMode.system); // без изменений
    await settings.setPaletteId(ThemeSettings.defaultPaletteId); // без изменений
    await settings.setPaletteId(''); // пустой id игнорируется

    expect(notifications, 0);
  });
}
