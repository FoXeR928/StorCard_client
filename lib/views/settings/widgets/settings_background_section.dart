import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/services/background_sync.dart';

/// Секция «Фоновая работа» на странице «Синхронизация и сервер».
///
/// Переключатель включает/выключает периодическую фоновую задачу
/// (WorkManager, интервал 15 минут, только при наличии сети).
class SettingsBackgroundSection extends StatelessWidget {
  const SettingsBackgroundSection({super.key});

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<BackgroundSyncSettings>();
    final supported = settings.isSupported;

    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.sync_outlined),
          title: const Text('Фоновая синхронизация'),
          subtitle: Text(
            supported
                ? 'Автоматически синхронизировать карты и обновлять сессию '
                      'в фоне'
                : 'Доступно только на Android и iOS',
          ),
          value: settings.enabled,
          onChanged: supported
              ? (value) => settings.setEnabled(value)
              : null,
        ),
        if (supported && settings.enabled)
          ListTile(
            leading: const Icon(Icons.play_circle_outline),
            title: const Text('Проверить сейчас'),
            subtitle: const Text('Запустить фоновую задачу немедленно'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _runNow(context, settings),
          ),
      ],
    );
  }

  Future<void> _runNow(
    BuildContext context,
    BackgroundSyncSettings settings,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    await settings.runNow();
    messenger.showSnackBar(
      const SnackBar(
        content: Text('Фоновая задача поставлена в очередь'),
      ),
    );
  }
}
