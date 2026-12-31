import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../models/webdav_config.dart';

/// Абстракция над платформенным безопасным хранилищем.
/// Позволяет подменять бэкенд в тестах и на разных платформах.
abstract class SecureStorageBackend {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<void> deleteAll();
}

/// Реализация по умолчанию поверх `flutter_secure_storage`.
class FlutterSecureStorageBackend implements SecureStorageBackend {
  FlutterSecureStorageBackend({FlutterSecureStorage? storage})
    : _storage = storage ?? FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<void> deleteAll() => _storage.deleteAll();
}

/// In-memory бэкенд для тестов (не использует платформенные каналы).
class InMemorySecureStorageBackend implements SecureStorageBackend {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async {
    _values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    _values.remove(key);
  }

  @override
  Future<void> deleteAll() async {
    _values.clear();
  }
}

/// Безопасное хранилище настроек приложения (WebDAV-учётные данные и т.п.).
class SecureStorageService {
  SecureStorageService({SecureStorageBackend? backend})
    : _backend = backend ?? FlutterSecureStorageBackend();

  static final SecureStorageService instance = SecureStorageService();

  /// Ключ, под которым хранится конфигурация WebDAV (включая пароль).
  static const String webDavConfigKey = 'storcard.webdav.config';

  final SecureStorageBackend _backend;

  Future<void> saveWebDavConfig(WebDavConfig config) async {
    await _backend.write(webDavConfigKey, jsonEncode(config.toJson()));
  }

  Future<WebDavConfig?> loadWebDavConfig() async {
    final String? raw;
    try {
      raw = await _backend.read(webDavConfigKey);
    } catch (_) {
      // Платформенное хранилище может быть недоступно — не роняем приложение.
      return null;
    }
    if (raw == null || raw.isEmpty) return null;

    try {
      final dynamic decoded = jsonDecode(raw);
      if (decoded is Map) {
        return WebDavConfig.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // Повреждённые данные не должны ронять приложение.
    }
    return null;
  }

  Future<void> deleteWebDavConfig() => _backend.delete(webDavConfigKey);

  Future<void> clear() => _backend.deleteAll();
}
