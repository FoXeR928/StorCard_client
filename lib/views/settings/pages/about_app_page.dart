import 'package:flutter/material.dart';

import '../../../core/widgets/section_header.dart';
import '../widgets/settings_app_section.dart';

class AboutAppPage extends StatelessWidget {
  const AboutAppPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('О приложении')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: const [
          SectionHeader('Информация'),
          SettingsAppSection(),
        ],
      ),
    );
  }
}
