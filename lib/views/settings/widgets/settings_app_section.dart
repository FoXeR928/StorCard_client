import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../data/services/admin_service.dart';
import '../../../data/services/app_info_service.dart';

class SettingsAppSection extends StatelessWidget {
  const SettingsAppSection({super.key});

  /// Ссылка на репозиторий клиента на GitHub.
  static const String repoUrl = 'https://github.com/FoXeR928/StorCard_client';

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
        ListTile(
          leading: const Icon(Icons.source_outlined),
          title: const Text('Исходный код на GitHub'),
          subtitle: const Text(repoUrl),
          trailing: const Icon(Icons.open_in_new),
          onTap: () => _openRepository(context),
        ),
        const _ServerStatusTile(),
      ],
    );
  }

  /// Открывает ссылку на репозиторий во внешнем приложении;
  /// если открыть не удалось — копирует её в буфер обмена.
  Future<void> _openRepository(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final uri = Uri.parse(repoUrl);
    var launched = false;
    try {
      launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      launched = false;
    }
    if (!launched) {
      await Clipboard.setData(const ClipboardData(text: repoUrl));
      messenger.showSnackBar(
        const SnackBar(content: Text('Ссылка скопирована в буфер обмена')),
      );
    }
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

