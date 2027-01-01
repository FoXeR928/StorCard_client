import 'package:flutter/material.dart';

/// Одна фиксированная палитра приложения — seed-цвет Material 3.
class AppPalette {
  const AppPalette({required this.id, required this.label, required this.seed});

  final String id;
  final String label;
  final Color seed;
}

/// Таблица фиксированных палитр (ось 2 модели темы).
///
/// Первой опцией в UI идёт «Авто» (системная палитра Material You) — это не
/// элемент этой таблицы, а режим `PaletteMode.system` (см. `ThemeSettings`).
class AppPalettes {
  const AppPalettes._();

  /// Палитра по умолчанию — фирменный зелёный (совпадает с
  /// `ThemeSettings.defaultPaletteId` и seed-цветом `AppTheme`).
  /// Также используется как fallback, когда системная палитра недоступна.
  static const String defaultId = 'green';

  static const List<AppPalette> all = [
    AppPalette(id: 'green', label: 'Зелёный', seed: Color(0xFF2E7D32)),
    AppPalette(id: 'blue', label: 'Синий', seed: Color(0xFF1565C0)),
    AppPalette(id: 'purple', label: 'Фиолетовый', seed: Color(0xFF6A1B9A)),
    AppPalette(id: 'teal', label: 'Бирюзовый', seed: Color(0xFF00897B)),
    AppPalette(id: 'orange', label: 'Оранжевый', seed: Color(0xFFEF6C00)),
    AppPalette(id: 'red', label: 'Красный', seed: Color(0xFFC62828)),
  ];

  /// Возвращает палитру по id или фирменную зелёную, если id неизвестен.
  static AppPalette byId(String id) =>
      all.firstWhere((p) => p.id == id, orElse: () => all.first);
}
