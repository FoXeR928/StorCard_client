import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/dialogs.dart';
import '../../../core/widgets/section_header.dart';
import '../../../data/services/auth_service.dart';
import '../../../data/services/sync_service.dart';
import '../widgets/settings_account_section.dart';
import '../widgets/settings_background_section.dart';
import '../widgets/settings_sync_section.dart';

class ServerSyncPage extends StatelessWidget {
  const ServerSyncPage({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthService>();
    final sync = context.watch<SyncService>();

    return Scaffold(
      appBar: AppBar(title: const Text('Синхронизация и сервер')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const SectionHeader('Аккаунт'),
          SettingsAccountSection(auth: auth),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: Text(
              'Сервер поддерживает совместный доступ: картами можно делиться '
              'с ролями просмотр/редактирование и передавать владение. '
              'Чужие карты, которыми поделились с вами, не попадают в ваши '
              'бэкапы и экспорт.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          const SectionHeader('Синхронизация'),
          SettingsSyncSection(sync: sync, auth: auth),
          const SectionHeader('Фоновая работа'),
          const SettingsBackgroundSection(),
          if (auth.isLoggedIn) ...[
            const SizedBox(height: 16),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _LogoutButton(auth: auth),
            ),
          ],
        ],
      ),
    );
  }
}

class _LogoutButton extends StatelessWidget {
  const _LogoutButton({required this.auth});
  final AuthService auth;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: () async {
        final ok = await confirmDialog(
          context,
          title: 'Выйти из аккаунта?',
          content:
              'Карты останутся на устройстве, но перестанут синхронизироваться.',
          confirmLabel: 'Выйти',
          destructive: true,
        );
        if (!ok || !context.mounted) return;
        await auth.logout();
        if (context.mounted) {
          Navigator.of(context).popUntil((route) => route.isFirst);
        }
      },
      icon: const Icon(Icons.logout),
      label: const Text('Выйти из аккаунта'),
      style: OutlinedButton.styleFrom(
        padding: const EdgeInsets.symmetric(vertical: 16),
        foregroundColor: Theme.of(context).colorScheme.error,
      ),
    );
  }
}
