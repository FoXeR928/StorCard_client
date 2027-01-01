import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../core/utils/date_format.dart';
import '../../../core/utils/dialogs.dart';
import '../../../core/widgets/error_banner.dart';
import '../../../core/widgets/section_header.dart';
import '../../../data/models/webdav_config.dart';
import '../../../data/models/webdav_file_info.dart';
import '../../../data/services/webdav_backup_service.dart';

class WebDavBackupPage extends StatefulWidget {
  const WebDavBackupPage({super.key});

  @override
  State<WebDavBackupPage> createState() => _WebDavBackupPageState();
}

class _WebDavBackupPageState extends State<WebDavBackupPage> {
  final _formKey = GlobalKey<FormState>();
  final _urlController = TextEditingController();
  final _usernameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _pathController = TextEditingController(
    text: WebDavConfig.defaultRemotePath,
  );

  bool _obscurePassword = true;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_initialized) return;
    _initialized = true;

    final service = context.read<WebDavBackupService>();
    _applyConfig(service.config);

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await service.loadConfig();
      if (!mounted) return;
      _applyConfig(service.config);
      if (service.isConfigured) {
        await service.listBackups();
      }
    });
  }

  void _applyConfig(WebDavConfig? config) {
    if (config == null) return;
    _urlController.text = config.serverUrl;
    _usernameController.text = config.username;
    _passwordController.text = config.password;
    _pathController.text = config.remotePath;
  }

  @override
  void dispose() {
    _urlController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    _pathController.dispose();
    super.dispose();
  }

  WebDavConfig _buildConfig({WebDavConfig? base}) {
    final remotePath = _pathController.text.trim();
    return WebDavConfig(
      serverUrl: _urlController.text.trim(),
      username: _usernameController.text.trim(),
      password: _passwordController.text,
      remotePath: remotePath.isEmpty
          ? WebDavConfig.defaultRemotePath
          : remotePath,
      lastBackupAt: base?.lastBackupAt,
      autoBackupEnabled: base?.autoBackupEnabled ?? false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = context.watch<WebDavBackupService>();
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final busy = service.busy;
    final error = service.error;

    return Scaffold(
      appBar: AppBar(title: const Text('Резервное копирование WebDAV')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          const SectionHeader('Подключение'),
          if (error != null && error.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: ErrorBanner(text: error),
            ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextFormField(
                    controller: _urlController,
                    keyboardType: TextInputType.url,
                    decoration: const InputDecoration(
                      labelText: 'URL WebDAV',
                      hintText:
                          'https://cloud.example.com/remote.php/dav/files/user/',
                      prefixIcon: Icon(Icons.link),
                    ),
                    validator: _validateUrl,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _usernameController,
                    decoration: const InputDecoration(
                      labelText: 'Логин',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty)
                        ? 'Укажите логин'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _passwordController,
                    obscureText: _obscurePassword,
                    decoration: InputDecoration(
                      labelText: 'Пароль',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: _obscurePassword
                            ? 'Показать пароль'
                            : 'Скрыть пароль',
                        icon: Icon(
                          _obscurePassword
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                        ),
                        onPressed: () => setState(
                          () => _obscurePassword = !_obscurePassword,
                        ),
                      ),
                    ),
                    validator: (v) =>
                        (v == null || v.isEmpty) ? 'Укажите пароль' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _pathController,
                    decoration: const InputDecoration(
                      labelText: 'Целевая папка',
                      hintText: WebDavConfig.defaultRemotePath,
                      prefixIcon: Icon(Icons.folder_outlined),
                      helperText:
                          'Папка должна существовать: приложение не создаёт её автоматически',
                      helperMaxLines: 2,
                    ),
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: busy ? null : () => _testConnection(service),
                    icon: busy
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.wifi_tethering),
                    label: const Text('Проверить подключение'),
                  ),
                  const SizedBox(height: 8),
                  FilledButton.icon(
                    onPressed: busy ? null : () => _saveSettings(service),
                    icon: const Icon(Icons.save_outlined),
                    label: const Text('Сохранить настройки'),
                  ),
                ],
              ),
            ),
          ),
          const SectionHeader('Резервное копирование'),
          ListTile(
            leading: Icon(Icons.cloud_upload_outlined, color: scheme.primary),
            title: const Text('Создать резервную копию сейчас'),
            subtitle: Text(_lastBackupText(service)),
            trailing: busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.chevron_right),
            onTap: busy ? null : () => _backupNow(service),
          ),
          SwitchListTile(
            secondary: Icon(Icons.autorenew, color: scheme.primary),
            title: const Text('Автоматическое резервное копирование'),
            subtitle: Text(
              (service.config?.autoBackupEnabled ?? false)
                  ? 'Копия создаётся в фоне (не чаще раза в 12 часов)'
                  : 'Нужна включённая фоновая синхронизация и пароль',
            ),
            value: service.config?.autoBackupEnabled ?? false,
            onChanged: (busy || !service.isConfigured)
                ? null
                : (value) => _toggleAutoBackup(service, value),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Копия шифруется паролем, который вы укажете. Без него '
              'восстановить карты не получится. В WebDAV сохраняются только '
              'ваши личные карты: карты, которыми с вами поделились другие '
              'пользователи, не выгружаются.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SectionHeader('Удалённые копии'),
          ..._buildBackupsSection(service, theme),
        ],
      ),
    );
  }

  List<Widget> _buildBackupsSection(
    WebDavBackupService service,
    ThemeData theme,
  ) {
    final scheme = theme.colorScheme;

    if (!service.isConfigured) {
      return [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Сначала сохраните настройки подключения к WebDAV.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ];
    }

    final backups = service.backups;
    final loading = service.loadingBackups;
    final busy = service.busy;

    return [
      ListTile(
        leading: const Icon(Icons.refresh),
        title: const Text('Обновить список'),
        subtitle: Text(
          backups.isEmpty
              ? 'Файлов на сервере пока нет'
              : 'Найдено копий: ${backups.length}',
        ),
        trailing: loading
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : null,
        onTap: loading ? null : () => _refreshBackups(service),
      ),
      if (backups.isEmpty && !loading)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'Резервные копии не найдены. Создайте первую копию — файл '
            'появится в целевой папке на сервере.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        )
      else
        ...backups.map(
          (file) => ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(file.name),
            subtitle: Text(_fileSubtitle(file)),
            trailing: TextButton.icon(
              onPressed: busy ? null : () => _restoreBackup(service, file),
              icon: const Icon(Icons.restore),
              label: const Text('Восстановить'),
            ),
          ),
        ),
    ];
  }

  String _lastBackupText(WebDavBackupService service) {
    final last = service.config?.lastBackupAt;
    if (last == null) return 'Бэкапов ещё не было';
    return 'Последний бэкап: ${formatDateTimeDdMmYyyyHm(last)}';
  }

  String _fileSubtitle(WebDavFileInfo file) {
    final parts = <String>[];
    final date = file.lastModified;
    if (date != null) parts.add(formatDateTimeDdMmYyyyHm(date));
    final size = file.size;
    if (size != null) parts.add(_formatSize(size));
    return parts.isEmpty ? 'Резервная копия' : parts.join(' • ');
  }

  String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes Б';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} КБ';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} МБ';
  }

  String? _validateUrl(String? value) {
    final url = value?.trim() ?? '';
    if (url.isEmpty) return 'Укажите URL WebDAV';
    final uri = Uri.tryParse(url);
    if (uri == null ||
        !(uri.isScheme('http') || uri.isScheme('https')) ||
        uri.host.isEmpty) {
      return 'URL должен начинаться с http:// или https://';
    }
    return null;
  }


  Future<void> _testConnection(WebDavBackupService service) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final error = await service.testConnection(
      _buildConfig(base: service.config),
    );
    if (!mounted) return;

    if (error == null) {
      showSnack(context, 'Подключение установлено, папка доступна');
    } else {
      showSnack(context, error, error: true);
    }
  }

  Future<void> _saveSettings(WebDavBackupService service) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final error = await service.saveConfig(_buildConfig(base: service.config));
    if (!mounted) return;

    if (error != null) {
      showSnack(context, error, error: true);
      return;
    }

    showSnack(context, 'Настройки WebDAV сохранены');
    await service.listBackups();
  }

  Future<void> _refreshBackups(WebDavBackupService service) async {
    final error = await service.listBackups();
    if (!mounted) return;
    if (error != null) {
      showSnack(context, error, error: true);
    }
  }

  Future<void> _backupNow(WebDavBackupService service) async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final saveError = await service.saveConfig(
      _buildConfig(base: service.config),
    );
    if (!mounted) return;
    if (saveError != null) {
      showSnack(context, saveError, error: true);
      return;
    }

    final password = await promptDialog(
      context,
      title: 'Пароль шифрования',
      label: 'Придумайте пароль для резервной копии',
      obscure: true,
      validator: (v) =>
          (v == null || v.length < WebDavBackupService.minPasswordLength)
          ? 'Минимум ${WebDavBackupService.minPasswordLength} символа'
          : null,
    );
    if (password == null || password.isEmpty || !mounted) return;

    final error = await service.backupNow(backupPassword: password);
    if (!mounted) return;

    if (error == null) {
      final fileName = service.lastBackupFileName ?? '';
      showSnack(context, 'Резервная копия создана: $fileName');
      await service.listBackups();
    } else {
      showSnack(context, error, error: true);
    }
  }

  Future<void> _toggleAutoBackup(
    WebDavBackupService service,
    bool value,
  ) async {
    if (!value) {
      await service.setAutoBackupEnabled(false);
      await service.deleteBackupPassword();
      if (!mounted) return;
      showSnack(context, 'Автоматическое резервное копирование выключено');
      return;
    }

    final password = await promptDialog(
      context,
      title: 'Пароль шифрования',
      label: 'Пароль для автоматических копий',
      obscure: true,
      validator: (v) =>
          (v == null || v.length < WebDavBackupService.minPasswordLength)
          ? 'Минимум ${WebDavBackupService.minPasswordLength} символа'
          : null,
    );
    if (password == null || password.isEmpty || !mounted) return;

    await service.saveBackupPassword(password);
    await service.setAutoBackupEnabled(true);
    if (!mounted) return;
    showSnack(
      context,
      'Авто-бэкап включён. Пароль сохранён в защищённом хранилище.',
    );
  }

  Future<void> _restoreBackup(
    WebDavBackupService service,
    WebDavFileInfo file,
  ) async {
    final confirmed = await confirmDialog(
      context,
      title: 'Восстановить копию?',
      content:
          'Карты из файла «${file.name}» будут добавлены в локальную базу. '
          'Существующие карты с тем же штрихкодом обновятся, если у них нет '
          'несохранённых изменений.',
      confirmLabel: 'Восстановить',
    );
    if (!confirmed || !mounted) return;

    final password = await promptDialog(
      context,
      title: 'Пароль от резервной копии',
      label: 'Введите пароль шифрования',
      obscure: true,
    );
    if (password == null || password.isEmpty || !mounted) return;

    final error = await service.restoreBackup(
      fileName: file.name,
      backupPassword: password,
    );
    if (!mounted) return;

    if (error != null) {
      showSnack(context, error, error: true);
      return;
    }

    final result = service.lastImportResult;
    if (result == null) {
      showSnack(context, 'Восстановление завершено');
      return;
    }
    showSnack(
      context,
      'Импорт завершён: добавлено ${result.inserted}, '
      'обновлено ${result.updated}, пропущено ${result.skipped}',
    );
  }
}

