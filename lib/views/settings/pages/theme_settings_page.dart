import 'package:flutter/material.dart';

import '../widgets/settings_theme_section.dart';

class ThemeSettingsPage extends StatelessWidget {
  const ThemeSettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Тема и цвет')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: const [SettingsThemeSection()],
      ),
    );
  }
}
