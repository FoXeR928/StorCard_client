import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/app_palettes.dart';
import '../../core/utils/date_format.dart';
import '../../core/widgets/section_header.dart';
import '../../data/services/app_info_service.dart';
import '../../data/services/auth_service.dart';
import '../../data/services/display_settings.dart';
import '../../data/services/sync_service.dart';
import '../../data/services/theme_settings.dart';
import '../../data/services/webdav_backup_service.dart';
import '../../viewmodels/cards_viewmodel.dart';
import 'pages/about_app_page.dart';
import 'pages/admin_menu_page.dart';
import 'pages/data_management_page.dart';
import 'pages/display_settings_page.dart';
import 'pages/server_sync_page.dart';
import 'pages/theme_settings_page.dart';
import 'pages/webdav_backup_page.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final isAdmin = context.select<AuthService, bool>((a) => a.isAdmin);
    final info = AppInfoService.instance.cached;

    return Scaffold(
      appBar: AppBar(title: const Text('Настройки')),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 8),
        children: [
          const SectionHeader('Подключения и данные'),
          _SettingsTile(
            icon: Icons.cloud_sync_outlined,
            title: 'Синхронизация и сервер',
            subtitle: const _SyncSubtitle(),
            onTap: () => _open(context, const ServerSyncPage()),
          ),
          _SettingsTile(
            icon: Icons.backup_outlined,
            title: 'Резервное копирование WebDAV',
            subtitle: const _WebDavSubtitle(),
            onTap: () => _open(context, const WebDavBackupPage()),
          ),
          _SettingsTile(
            icon: Icons.storage_outlined,
            title: 'База данных и файлы',
            subtitle: const _CardsCountSubtitle(),
            onTap: () => _open(context, const DataManagementPage()),
          ),
          const SectionHeader('Внешний вид и тема'),
          _SettingsTile(
            icon: Icons.palette_outlined,
            title: 'Тема и цвет',
            subtitle: const _ThemeSubtitle(),
            onTap: () => _open(context, const ThemeSettingsPage()),
          ),
          _SettingsTile(
            icon: Icons.brightness_6_outlined,
            title: 'Яркость кода',
            subtitle: const _DisplaySubtitle(),
            onTap: () => _open(context, const DisplaySettingsPage()),
          ),
          const SectionHeader('Приложение'),
          _SettingsTile(
            icon: Icons.info_outline,
            title: 'О приложении',
            subtitle: Text(_aboutSubtitle(info)),
            onTap: () => _open(context, const AboutAppPage()),
          ),
          if (isAdmin) ...[
            const SectionHeader('Администратору', accent: true),
            _SettingsTile(
              icon: Icons.admin_panel_settings_outlined,
              title: 'Администрирование',
              subtitle: const Text('Пользователи, все карты, миграция сервера'),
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

  static String _aboutSubtitle(AppInfo? info) {
    final name = info?.appName ?? 'StorCard';
    final version = info?.versionFull;
    return version == null ? name : '$name $version';
  }
}
// --- Подписи плиток (изолированные перерисовки через context.select) ---

class _SyncSubtitle extends StatelessWidget {
  const _SyncSubtitle();

  @override
  Widget build(BuildContext context) {
    final auth = context.select<AuthService, (bool, String?)>(
      (a) => (a.isLoggedIn, a.serverUrl),
    );
    final sync = context.select<SyncService, (SyncState, DateTime?)>(
      (s) => (s.state, s.lastSyncAt),
    );
    final (isLoggedIn, serverUrl) = auth;
    final (state, lastSyncAt) = sync;

    if (!isLoggedIn) {
      return const Text('Автономный режим • данные только на устройстве');
    }
    final server = serverUrl ?? '';
    if (state == SyncState.syncing) return Text('$server • синхронизация…');
    if (state == SyncState.error) {
      return Text('$server • ошибка синхронизации');
    }
    if (lastSyncAt == null) return Text('$server • ещё не синхронизировалось');
    return Text('$server • обновлено в ${formatTimeHm(lastSyncAt)}');
  }
}

class _WebDavSubtitle extends StatelessWidget {
  const _WebDavSubtitle();

  @override
  Widget build(BuildContext context) {
    final data = context.select<WebDavBackupService, (bool, DateTime?, String?)>(
      (w) => (w.isConfigured, w.config?.lastBackupAt, w.error),
    );
    final (isConfigured, lastBackupAt, error) = data;

    if (!isConfigured) return const Text('Не настроено');
    if (error != null && error.isNotEmpty) return Text(error);
    if (lastBackupAt == null) {
      return const Text('Настроено • резервных копий ещё не было');
    }
    return Text('Готово (бэкап: ${formatBackupMoment(lastBackupAt)})');
  }
}

class _CardsCountSubtitle extends StatelessWidget {
  const _CardsCountSubtitle();

  @override
  Widget build(BuildContext context) {
    final count = context.select<CardsViewModel, int>((vm) => vm.cards.length);
    return Text('Карт в локальной базе: $count');
  }
}

class _ThemeSubtitle extends StatelessWidget {
  const _ThemeSubtitle();

  @override
  Widget build(BuildContext context) {
    final data = context.select<ThemeSettings, (ThemeMode, PaletteMode, String)>(
      (t) => (t.brightnessMode, t.paletteMode, t.paletteId),
    );
    final (mode, paletteMode, paletteId) = data;

    final brightness = switch (mode) {
      ThemeMode.system => 'Система',
      ThemeMode.light => 'Светлая',
      ThemeMode.dark => 'Тёмная',
    };
    final palette = paletteMode == PaletteMode.system
        ? 'Автоматически'
        : AppPalettes.byId(paletteId).label;
    return Text('$brightness • $palette');
  }
}

class _DisplaySubtitle extends StatelessWidget {
  const _DisplaySubtitle();

  @override
  Widget build(BuildContext context) {
    final data = context.select<DisplaySettings, (BrightnessMode, double)>(
      (d) => (d.mode, d.manualBrightness),
    );
    final (mode, manualBrightness) = data;

    if (mode == BrightnessMode.automatic) {
      return const Text('Яркость штрихкода: авто');
    }
    return Text('Яркость штрихкода: ${(manualBrightness * 100).round()}%');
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
  final Widget subtitle;
  final VoidCallback onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      leading: Icon(icon, color: accent ? scheme.primary : null),
      title: Text(title),
      subtitle: subtitle,
      trailing: const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}
