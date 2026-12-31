import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/widgets/section_header.dart';
import '../../data/services/app_info_service.dart';
import '../../data/services/auth_service.dart';
import '../../data/services/display_settings.dart';
import '../../data/services/sync_service.dart';
import '../../data/services/webdav_backup_service.dart';
import '../../viewmodels/cards_viewmodel.dart';
import 'pages/about_app_page.dart';
import 'pages/admin_menu_page.dart';
import 'pages/data_management_page.dart';
import 'pages/display_settings_page.dart';
import 'pages/server_sync_page.dart';
import 'pages/webdav_backup_page.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final sync = context.watch<SyncService>();
    final webdav = context.watch<WebDavBackupService>();
    final display = context.watch<DisplaySettings>();
    final vm = context.watch<CardsViewModel>();
    final info = AppInfoService.instance.cached;

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          const SectionHeader('Синхронизация и данные'),
          _SettingsTile(
            icon: Icons.cloud_sync_outlined,
            title: 'Синхронизация и сервер',
            subtitle: _syncSubtitle(auth, sync),
            onTap: () => _open(context, const ServerSyncPage()),
          ),
          _SettingsTile(
            icon: Icons.backup_outlined,
            title: 'Резервное копирование WebDAV',
            subtitle: _webDavSubtitle(webdav),
            onTap: () => _open(context, const WebDavBackupPage()),
          ),
          _SettingsTile(
            icon: Icons.storage_outlined,
            title: 'База данных и файлы',
            subtitle: 'Карт в локальной базе: ${vm.cards.length}',
            onTap: () => _open(context, const DataManagementPage()),
          ),
          const SectionHeader('Приложение'),
          _SettingsTile(
            icon: Icons.brightness_6_outlined,
            title: 'Внешний вид',
            subtitle: _displaySubtitle(display),
            onTap: () => _open(context, const DisplaySettingsPage()),
          ),
          _SettingsTile(
            icon: Icons.info_outline,
            title: 'О приложении',
            subtitle: _aboutSubtitle(info),
            onTap: () => _open(context, const AboutAppPage()),
          ),
          if (auth.isAdmin) ...[
            const SectionHeader('Администратору', accent: true),
            _SettingsTile(
              icon: Icons.admin_panel_settings_outlined,
              title: 'Администрирование',
              subtitle: 'Пользователи, все карты, миграция сервера',
              accent: true,
              onTap: () => _open(context, const AdminMenuPage()),
            ),
          ],
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  void _open(BuildContext context, Widget page) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
  }

  String _syncSubtitle(AuthService auth, SyncService sync) {
    if (!auth.isLoggedIn) {
      return 'Автономный режим • данные только на устройстве';
    }
    final server = auth.serverUrl ?? '';
    if (sync.state == SyncState.syncing) {
      return '$server • синхронизация…';
    }
    if (sync.state == SyncState.error) {
      return '$server • ошибка синхронизации';
    }
    final last = sync.lastSyncAt;
    if (last == null) return '$server • ещё не синхронизировалось';
    final hh = last.hour.toString().padLeft(2, '0');
    final mm = last.minute.toString().padLeft(2, '0');
    return '$server • обновлено в $hh:$mm';
  }

  String _webDavSubtitle(WebDavBackupService webdav) {
    final config = webdav.config;
    if (config == null || !config.isConfigured) return 'Не настроено';

    final error = webdav.error;
    if (error != null && error.isNotEmpty) return error;

    final last = config.lastBackupAt;
    if (last == null) return 'Настроено • резервных копий ещё не было';
    return 'Готово (бэкап: ${_formatBackupDate(last)})';
  }

  String _formatBackupDate(DateTime value) {
    final local = value.toLocal();
    final now = DateTime.now();
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    final time = '$hh:$mm';
    final isToday =
        local.year == now.year &&
        local.month == now.month &&
        local.day == now.day;
    if (isToday) return 'сегодня в $time';
    final dd = local.day.toString().padLeft(2, '0');
    final mo = local.month.toString().padLeft(2, '0');
    return '$dd.$mo.${local.year} в $time';
  }

  String _displaySubtitle(DisplaySettings display) {
    if (display.mode == BrightnessMode.automatic) {
      return 'Яркость штрихкода: авто';
    }
    final percent = (display.manualBrightness * 100).round();
    return 'Яркость штрихкода: $percent%';
  }

  String _aboutSubtitle(AppInfo? info) {
    final name = info?.appName ?? 'StorCard';
    final version = info?.versionFull;
    return version == null ? name : '$name $version';
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.accent = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: accent ? scheme.primary : null),
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
