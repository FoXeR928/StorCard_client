import 'package:flutter/material.dart';

import '../../../core/widgets/section_header.dart';
import '../widgets/settings_admin_section.dart';

class AdminMenuPage extends StatelessWidget {
  const AdminMenuPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Администрирование')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: const [
          SectionHeader('Администрирование', accent: true),
          SettingsAdminSection(),
        ],
      ),
    );
  }
}
