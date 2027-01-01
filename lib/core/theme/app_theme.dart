import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

class AppTheme {
  static const _seed = Color(0xFF2E7D32);
  static const _radius = BorderRadius.all(Radius.circular(14));

  /// Приоритет источников цвета:
  /// 1. [dynamicScheme] — динамическая схема от системы (Material You);
  /// 2. [seed] — seed-цвет выбранной фиксированной палитры;
  /// 3. фирменный зелёный [._seed] — fallback.
  static ThemeData light({ColorScheme? dynamicScheme, Color? seed}) => _build(
    dynamicScheme ??
        ColorScheme.fromSeed(
          seedColor: seed ?? _seed,
          brightness: Brightness.light,
        ),
  );

  /// Строит тёмную тему. См. [light] — приоритет источников цвета тот же.
  static ThemeData dark({ColorScheme? dynamicScheme, Color? seed}) => _build(
    dynamicScheme ??
        ColorScheme.fromSeed(
          seedColor: seed ?? _seed,
          brightness: Brightness.dark,
        ),
  );

  static ThemeData _build(ColorScheme scheme) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      scaffoldBackgroundColor: scheme.surfaceContainerLowest,
      // Фон перехода между экранами обязан совпадать с фоном Scaffold.
      // По умолчанию Material 3 красит «подложку» перехода в scheme.surface,
      // а тело — в surfaceContainerLowest, из-за чего при навигации в тёмной
      // теме заметно «мигание» цвета.
      pageTransitionsTheme: PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(
            backgroundColor: scheme.surfaceContainerLowest,
          ),
          TargetPlatform.iOS: const CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: const CupertinoPageTransitionsBuilder(),
          TargetPlatform.linux: const ZoomPageTransitionsBuilder(),
          TargetPlatform.windows: const ZoomPageTransitionsBuilder(),
          TargetPlatform.fuchsia: const ZoomPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: 0,
        scrolledUnderElevation: 2,
        // Прозрачная тонировка поверхности: убирает «мигание» цвета AppBar
        // в тёмной теме, когда содержимое уходит под панель — иначе Material 3
        // накладывает primary-тонировку (surfaceTint) поверх фона, и цвет
        // панели «моргает» при переключении между окнами/экранами.
        surfaceTintColor: Colors.transparent,
        centerTitle: false,
        titleTextStyle: TextStyle(
          color: scheme.onSurface,
          fontSize: 22,
          fontWeight: FontWeight.w600,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.4),
        border: const OutlineInputBorder(
          borderRadius: _radius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: const OutlineInputBorder(
          borderRadius: _radius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: _radius,
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: _radius),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: _radius),
          textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primaryContainer,
        foregroundColor: scheme.onPrimaryContainer,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(18)),
        ),
      ),
      listTileTheme: const ListTileThemeData(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(12)),
        ),
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      ),
      cardTheme: const CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(16)),
        ),
      ),
    );
  }
}
