import 'package:flutter/foundation.dart';

import '../models/backup_import_result.dart';
import '../models/webdav_config.dart';
import '../models/webdav_file_info.dart';
import '../remote/webdav_client.dart';
import 'auth_service.dart';
import 'backup_service.dart';
import 'card_repository.dart';
import 'secure_storage_service.dart';

/// Сервис резервного копирования карт через WebDAV.
///
/// Работает независимо от кастомного сервера StorCard: читает локальную
/// БД (единственный источник правды), формирует зашифрованный снапшот и
/// выгружает его в существующую папку на WebDAV-сервере.
/// Папки на сервере никогда не создаются автоматически (`MKCOL` запрещён).
class WebDavBackupService extends ChangeNotifier {
  WebDavBackupService({
    required SecureStorageService storage,
    required CardRepository repository,
    required AuthService auth,
    BackupService? backupService,
    WebDavClient Function(WebDavConfig config)? clientFactory,
  }) : _storage = storage,
       _repository = repository,
       _auth = auth,
       _backupService = backupService ?? BackupService.instance,
       _clientFactory = clientFactory ?? _defaultClientFactory;

  /// Расширение файлов резервных копий.
  static const String backupFileExtension = '.storcard';

  /// Минимальная длина пароля шифрования резервной копии.
  static const int minPasswordLength = 4;

  /// Минимальный интервал между автоматическими (фоновыми) резервными
  /// копиями, чтобы не засорять папку на сервере.
  static const Duration autoBackupMinInterval = Duration(hours: 12);

  static WebDavClient _defaultClientFactory(WebDavConfig config) =>
      WebDavClient(config: config);

  final SecureStorageService _storage;
  final CardRepository _repository;
  final AuthService _auth;
  final BackupService _backupService;
  final WebDavClient Function(WebDavConfig config) _clientFactory;

  WebDavConfig? _config;
  bool _busy = false;
  bool _loadingBackups = false;
  String? _error;
  List<WebDavFileInfo> _backups = <WebDavFileInfo>[];
  BackupImportResult? _lastImportResult;
  String? _lastBackupFileName;

  // --- Состояние ---

  WebDavConfig? get config => _config;
  bool get isConfigured => _config?.isConfigured ?? false;
  bool get busy => _busy;
  bool get loadingBackups => _loadingBackups;
  String? get error => _error;
  List<WebDavFileInfo> get backups => List.unmodifiable(_backups);
  BackupImportResult? get lastImportResult => _lastImportResult;
  String? get lastBackupFileName => _lastBackupFileName;

  void clearError() {
    if (_error == null) return;
    _error = null;
    notifyListeners();
  }

  // --- Конфигурация ---

  /// Загружает сохранённую конфигурацию WebDAV из защищённого хранилища.
  Future<void> loadConfig() async {
    try {
      _config = await _storage.loadWebDavConfig();
    } catch (_) {
      _config = null;
    }
    notifyListeners();
  }

  /// Проверяет обязательные поля конфигурации.
  String? validateConfig(WebDavConfig config) {
    if (!config.hasValidServerUrl) {
      return 'Укажите корректный URL WebDAV (http:// или https://)';
    }
    if (config.username.trim().isEmpty) return 'Укажите логин WebDAV';
    if (config.password.isEmpty) return 'Укажите пароль WebDAV';
    return null;
  }

  /// Сохраняет конфигурацию в защищённом хранилище.
  /// Возвращает null при успехе или текст ошибки.
  Future<String?> saveConfig(WebDavConfig config) async {
    final validation = validateConfig(config);
    if (validation != null) return _fail(validation);

    try {
      await _storage.saveWebDavConfig(config);
    } catch (e) {
      return _fail('Не удалось сохранить настройки WebDAV: $e');
    }

    _config = config;
    _error = null;
    notifyListeners();
    return null;
  }

  /// Удаляет сохранённую конфигурацию WebDAV.
  Future<void> deleteConfig() async {
    await _storage.deleteWebDavConfig();
    _config = null;
    _backups = <WebDavFileInfo>[];
    _lastImportResult = null;
    _lastBackupFileName = null;
    _error = null;
    notifyListeners();
  }

  // --- Проверка подключения ---

  /// Проверяет авторизацию и наличие целевой папки на сервере.
  ///
  /// Папка не создаётся: при 404/409 возвращается понятная ошибка.
  /// Возвращает null при успехе или текст ошибки.
  Future<String?> testConnection(WebDavConfig config) async {
    final validation = validateConfig(config);
    if (validation != null) return _fail(validation);

    _busy = true;
    _error = null;
    notifyListeners();

    try {
      await _clientFactory(config).checkFolderExists(
        config.normalizedRemotePath,
      );
      _error = null;
      return null;
    } on WebDavException catch (e) {
      return _fail(e.message);
    } catch (e) {
      return _fail('Ошибка проверки подключения: $e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }


  // --- Резервное копирование ---

  /// Создаёт зашифрованную резервную копию карт и загружает её на WebDAV.
  ///
  /// Возвращает null при успехе или текст ошибки.
  Future<String?> backupNow({required String backupPassword}) async {
    final config = _config;
    if (config == null || !config.isConfigured) {
      return _fail('Сначала настройте и сохраните WebDAV');
    }
    if (backupPassword.length < minPasswordLength) {
      return _fail(
        'Пароль шифрования должен быть не короче $minPasswordLength символов',
      );
    }

    _busy = true;
    _error = null;
    _lastBackupFileName = null;
    notifyListeners();

    try {
      // Выгружаем только личные карты: расшаренные чужие не бэкапим, чтобы
      // не размножать чужие данные и не конфликтовать при восстановлении.
      final cards = await _repository.getOwnCardsForBackup(_auth.username);
      final payload = _backupService.createBackupPayload(
        cards: cards,
        password: backupPassword,
      );
      final fileName = _generateBackupFileName();
      await _clientFactory(config).uploadFile(
        folderPath: config.normalizedRemotePath,
        fileName: fileName,
        data: payload,
      );

      final updated = config.copyWith(lastBackupAt: DateTime.now());
      await _storage.saveWebDavConfig(updated);
      _config = updated;
      _lastBackupFileName = fileName;
      _error = null;
      return null;
    } on WebDavException catch (e) {
      return _fail(e.message);
    } catch (e) {
      return _fail('Не удалось создать резервную копию: $e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// Создаёт автоматическую (фоновую) резервную копию, если она «просрочена».
  ///
  /// Возвращает `true`, если копия реально создана. Пропускает работу, если
  /// WebDAV не настроен или с момента последнего бэкапа прошло меньше
  /// [autoBackupMinInterval].
  Future<bool> autoBackupIfDue({required String password}) async {
    final config = _config;
    if (config == null || !config.isConfigured) return false;

    final last = config.lastBackupAt;
    if (last != null &&
        DateTime.now().difference(last) < autoBackupMinInterval) {
      return false;
    }

    final error = await backupNow(backupPassword: password);
    return error == null;
  }

  /// Включает/выключает автоматическое резервное копирование в конфигурации.
  Future<void> setAutoBackupEnabled(bool value) async {
    final config = _config;
    if (config == null) return;
    final updated = config.copyWith(autoBackupEnabled: value);
    await _storage.saveWebDavConfig(updated);
    _config = updated;
    notifyListeners();
  }

  /// Сохраняет пароль шифрования резервных копий (для фонового авто-бэкапа).
  Future<void> saveBackupPassword(String password) =>
      _storage.saveWebDavBackupPassword(password);

  /// Читает сохранённый пароль шифрования резервных копий.
  Future<String?> loadBackupPassword() => _storage.loadWebDavBackupPassword();

  /// Удаляет сохранённый пароль шифрования резервных копий.
  Future<void> deleteBackupPassword() =>
      _storage.deleteWebDavBackupPassword();

  /// Получает список резервных копий (`.storcard`) из целевой папки.
  ///
  /// Сохраняет результат в [backups]. Возвращает null при успехе или текст
  /// ошибки.
  Future<String?> listBackups() async {
    final config = _config;
    if (config == null || !config.isConfigured) {
      _backups = <WebDavFileInfo>[];
      notifyListeners();
      return 'WebDAV не настроен';
    }

    _loadingBackups = true;
    _error = null;
    notifyListeners();

    try {
      final files = await _clientFactory(config).listFiles(
        config.normalizedRemotePath,
      );
      final result = files.where((f) => f.isBackupFile).toList()
        ..sort(_compareBackups);
      _backups = result;
      _error = null;
      return null;
    } on WebDavException catch (e) {
      _backups = <WebDavFileInfo>[];
      return _fail(e.message);
    } catch (e) {
      _backups = <WebDavFileInfo>[];
      return _fail('Не удалось получить список резервных копий: $e');
    } finally {
      _loadingBackups = false;
      notifyListeners();
    }
  }


  // --- Восстановление ---

  /// Скачивает резервную копию с WebDAV, расшифровывает и импортирует карты
  /// в локальную БД. Возвращает null при успехе или текст ошибки.
  Future<String?> restoreBackup({
    required String fileName,
    required String backupPassword,
  }) async {
    final config = _config;
    if (config == null || !config.isConfigured) {
      return _fail('Сначала настройте и сохраните WebDAV');
    }
    if (backupPassword.isEmpty) {
      return _fail('Введите пароль от резервной копии');
    }

    _busy = true;
    _error = null;
    _lastImportResult = null;
    notifyListeners();

    try {
      final bytes = await _clientFactory(config).downloadFile(
        folderPath: config.normalizedRemotePath,
        fileName: fileName,
      );
      final cards = _backupService.parseBackupPayload(
        bytes: bytes,
        password: backupPassword,
      );
      if (cards == null) {
        return _fail('Неверный пароль или файл резервной копии повреждён');
      }

      final result = await _repository.importCardsFromBackup(
        cards,
        ownerLogin: _auth.username,
      );
      _lastImportResult = result;
      _error = null;
      return null;
    } on WebDavException catch (e) {
      return _fail(e.message);
    } catch (e) {
      return _fail('Не удалось восстановить резервную копию: $e');
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  // --- Внутренние помощники ---

  String _generateBackupFileName() {
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-');
    return 'storcard_backup_$stamp$backupFileExtension';
  }

  String? _fail(String message) {
    _error = message;
    notifyListeners();
    return message;
  }

  static int _compareBackups(WebDavFileInfo a, WebDavFileInfo b) {
    final aDate = a.lastModified;
    final bDate = b.lastModified;
    if (aDate != null && bDate != null) return bDate.compareTo(aDate);
    if (aDate != null) return -1;
    if (bDate != null) return 1;
    return b.name.compareTo(a.name);
  }
}

