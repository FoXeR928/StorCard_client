import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../data/services/admin_service.dart';
import '../../../data/services/app_info_service.dart';

class SettingsAppSection extends StatelessWidget {
  const SettingsAppSection({super.key});

  @override
  Widget build(BuildContext context) {
    final info = AppInfoService.instance.cached;

    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.info_outline),
          title: const Text('Версия'),
          subtitle: Text(info?.versionFull ?? '—'),
        ),
        ListTile(
          leading: const Icon(Icons.code),
          title: Text(info?.appName ?? 'StorCard'),
          subtitle: Text(info?.description ?? 'Offline-first дисконтные карты'),
        ),
        const _ServerStatusTile(),
      ],
    );
  }
}

class _ServerStatusTile extends StatelessWidget {
  const _ServerStatusTile();

  @override
  Widget build(BuildContext context) {
    final admin = context.watch<AdminService>();
    return ListTile(
      leading: admin.checkingServer
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              admin.serverStatus != null
                  ? Icons.cloud_done_outlined
                  : Icons.cloud_off_outlined,
              color: admin.serverStatus != null ? Colors.green : Colors.grey,
            ),
      title: const Text('Сервер'),
      subtitle: Text(_subtitle(admin)),
      trailing: const Icon(Icons.refresh),
      onTap: admin.checkServerStatus,
    );
  }

  String _subtitle(AdminService admin) {
    if (admin.checkingServer) return 'Проверяем…';
    if (admin.serverStatus != null) return 'Доступен: ${admin.serverStatus}';
    if (admin.lastError != null) return 'Недоступен: ${admin.lastError}';
    return 'Нажмите, чтобы проверить';
  }
}

