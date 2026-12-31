import 'package:flutter/material.dart';

import '../../../core/widgets/section_header.dart';
import '../widgets/settings_data_section.dart';

class DataManagementPage extends StatelessWidget {
  const DataManagementPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('База данных и файлы')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: const [
          SectionHeader('Локальная база данных'),
          SettingsDataSection(),
        ],
      ),
    );
  }
}
