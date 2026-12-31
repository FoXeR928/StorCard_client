import 'package:flutter/material.dart';

import '../../../core/widgets/section_header.dart';
import '../widgets/settings_display_section.dart';

class DisplaySettingsPage extends StatelessWidget {
  const DisplaySettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Внешний вид')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: const [
          SectionHeader('Отображение'),
          SettingsDisplaySection(),
        ],
      ),
    );
  }
}
