import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_palettes.dart';
import 'core/theme/app_theme.dart';
import 'data/services/app_info_service.dart';
import 'data/services/theme_settings.dart';
import 'views/auth/auth_gate.dart';

class DiscountCardsApp extends StatelessWidget {
  const DiscountCardsApp({super.key});

  @override
  Widget build(BuildContext context) {
    final info = AppInfoService.instance.cached;
    final settings = context.watch<ThemeSettings>();

    return DynamicColorBuilder(
      builder: (lightDynamic, darkDynamic) {
        // dynamic_color отдаёт ColorScheme из material_ui, а ThemeData
        // ждёт ColorScheme из flutter/material. Извлекаем seed-цвет
        // и пересобираем схему в нужном типе.
        ColorScheme? lightScheme;
        ColorScheme? darkScheme;
        Color? seed;

        if (settings.paletteMode == PaletteMode.system) {
          // Ось 2 = system: цвета берём из системной палитры (Material You).
          // Если система их не предоставила (старый Android, iOS, Desktop
          // или отключено в прошивке) — откат на первый предустановленный
          // цвет, чтобы тема оставалась контрастной.
          if (lightDynamic != null && darkDynamic != null) {
            lightScheme = ColorScheme.fromSeed(
              seedColor: lightDynamic.primary,
              brightness: Brightness.light,
            );
            darkScheme = ColorScheme.fromSeed(
              seedColor: darkDynamic.primary,
              brightness: Brightness.dark,
            );
          } else {
            seed = AppPalettes.all.first.seed;
          }
        } else {
          // Ось 2 = fixed: берём seed выбранной палитры, динамику игнорируем.
          seed = AppPalettes.byId(settings.paletteId).seed;
        }

        return MaterialApp(
          title: info?.appName ?? 'StorCard',
          debugShowCheckedModeBanner: false,
          themeMode: settings.brightnessMode,
          theme: AppTheme.light(dynamicScheme: lightScheme, seed: seed),
          darkTheme: AppTheme.dark(dynamicScheme: darkScheme, seed: seed),
          home: const AuthGate(),
        );
      },
    );
  }
}
