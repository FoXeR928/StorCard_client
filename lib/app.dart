import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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
    final seed = settings.seedColor;

    return MaterialApp(
      title: info?.appName ?? 'StorCard',
      debugShowCheckedModeBanner: false,
      themeMode: settings.themeMode,
      theme: AppTheme.light(seed: seed),
      darkTheme: AppTheme.dark(seed: seed),
      home: const AuthGate(),
    );
  }
}
