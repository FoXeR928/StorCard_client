import 'package:flutter_test/flutter_test.dart';
import 'package:storcard_client/data/models/webdav_config.dart';
import 'package:storcard_client/data/services/secure_storage_service.dart';

class _FakeBackend implements SecureStorageBackend {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }

  @override
  Future<void> deleteAll() async {
    values.clear();
  }
}

void main() {
  late _FakeBackend backend;
  late SecureStorageService storage;

  setUp(() {
    backend = _FakeBackend();
    storage = SecureStorageService(backend: backend);
  });

  group('WebDavConfig', () {
    test('значения по умолчанию и нормализация', () {
      const config = WebDavConfig(
        serverUrl: 'https://cloud.example.com/remote.php/dav/files/user/',
        username: 'user',
        password: 'secret',
      );

      expect(config.remotePath, WebDavConfig.defaultRemotePath);
      expect(config.remotePath, 'Backup/Storcard');
      expect(
        config.normalizedServerUrl,
        'https://cloud.example.com/remote.php/dav/files/user',
      );
      expect(config.normalizedRemotePath, 'Backup/Storcard');
      expect(config.hasValidServerUrl, true);
      expect(config.isConfigured, true);
    });

    test('URL без схемы не считается валидным', () {
      const config = WebDavConfig(
        serverUrl: 'cloud.example.com',
        username: 'user',
        password: 'secret',
      );

      expect(config.hasValidServerUrl, false);
      expect(config.isConfigured, false);
    });

    test('нормализация пути убирает лишние слэши и пустой путь', () {
      const config = WebDavConfig(
        serverUrl: 'https://example.com/dav',
        username: 'u',
        password: 'p',
        remotePath: '/Backup//Storcard/',
      );
      expect(config.normalizedRemotePath, 'Backup/Storcard');

      const emptyPath = WebDavConfig(
        serverUrl: 'https://example.com/dav',
        username: 'u',
        password: 'p',
        remotePath: '   ',
      );
      expect(emptyPath.normalizedRemotePath, WebDavConfig.defaultRemotePath);
    });

    test('copyWith обновляет поля и умеет очистить дату бэкапа', () {
      final config = WebDavConfig(
        serverUrl: 'https://example.com/dav',
        username: 'u',
        password: 'p',
        lastBackupAt: DateTime.utc(2026, 1, 2),
      );

      final updated = config.copyWith(
        remotePath: 'Other/Path',
        autoBackupEnabled: true,
        lastBackupAt: DateTime.utc(2026, 5, 6),
      );
      expect(updated.serverUrl, config.serverUrl);
      expect(updated.remotePath, 'Other/Path');
      expect(updated.autoBackupEnabled, true);
      expect(updated.lastBackupAt, DateTime.utc(2026, 5, 6));

      final cleared = updated.copyWith(clearLastBackupAt: true);
      expect(cleared.lastBackupAt, isNull);
    });
  });

  group('SecureStorageService', () {
    test('сохраняет и загружает WebDavConfig', () async {
      final last = DateTime.utc(2026, 12, 30, 12, 30);
      final config = WebDavConfig(
        serverUrl: 'https://cloud.example.com/remote.php/dav/files/user',
        username: 'user',
        password: 'secret',
        remotePath: 'Backup/Custom',
        lastBackupAt: last,
        autoBackupEnabled: true,
      );

      await storage.saveWebDavConfig(config);
      final loaded = await storage.loadWebDavConfig();

      expect(loaded, isNotNull);
      expect(loaded, equals(config));
      expect(loaded!.password, 'secret');
    });

    test('возвращает null, если конфигурация не сохранена', () async {
      expect(await storage.loadWebDavConfig(), isNull);
    });

    test('удаляет сохранённую конфигурацию', () async {
      const config = WebDavConfig(
        serverUrl: 'https://example.com/dav',
        username: 'u',
        password: 'p',
      );
      await storage.saveWebDavConfig(config);
      await storage.deleteWebDavConfig();

      expect(await storage.loadWebDavConfig(), isNull);
      expect(backend.values.containsKey(SecureStorageService.webDavConfigKey), false);
    });

    test('повреждённый JSON возвращает null', () async {
      await backend.write(
        SecureStorageService.webDavConfigKey,
        '{not valid json',
      );
      expect(await storage.loadWebDavConfig(), isNull);
    });

    test('InMemorySecureStorageBackend работает как fallback для тестов', () async {
      final fallback = SecureStorageService(
        backend: InMemorySecureStorageBackend(),
      );
      const config = WebDavConfig(
        serverUrl: 'https://example.com/dav',
        username: 'u',
        password: 'p',
      );

      await fallback.saveWebDavConfig(config);
      final loaded = await fallback.loadWebDavConfig();
      expect(loaded, equals(config));
    });
  });
}
