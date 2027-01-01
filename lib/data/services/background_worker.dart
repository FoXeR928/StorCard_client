import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import '../local/database_service.dart';
import '../remote/api_client.dart';
import '../remote/card_api.dart';
import 'auth_service.dart';
import 'card_repository.dart';
import 'secure_storage_service.dart';
import 'sync_service.dart';
import 'webdav_backup_service.dart';

/// Ключ настройки «Фоновая синхронизация» в [SharedPreferences].
///
/// Держим его здесь, а не в UI-слое, чтобы фоновый изолят мог прочитать флаг
/// без импорта виджетов и настроек.
const String kBackgroundSyncEnabledKey = 'background_sync_enabled';

/// Итог одного прогона фоновой задачи — используется для логов и тестов.
enum BackgroundSyncOutcome {
  /// Хотя бы один источник (сервер или WebDAV) отработал.
  completed,

  /// Фоновая синхронизация выключена в настройках.
  skippedDisabled,

  /// Нет подключения к сети — ждём следующего запуска.
  skippedOffline,

  /// Пользователь не авторизован и WebDAV не настроен.
  skippedNotConfigured,
}

/// Точка входа фонового изолята WorkManager.
///
/// Обязана быть top-level функцией с аннотацией `@pragma('vm:entry-point')`,
/// иначе движок не сможет её найти при запуске изолята.
@pragma('vm:entry-point')
void backgroundSyncDispatcher() {
  Workmanager().executeTask((taskName, inputData) async {
    try {
      WidgetsFlutterBinding.ensureInitialized();
      final outcome = await BackgroundSyncRunner().run();
      debugPrint('[StorCard/background] $taskName → ${outcome.name}');
    } catch (e, st) {
      // Никогда не роняем фоновый изолят: логируем и считаем задачу
      // выполненной, чтобы система не устраивала бесконечные ретраи.
      debugPrint('[StorCard/background] error: $e\n$st');
    }
    return true;
  });
}

/// Бизнес-логика фонового прогона, вынесенная из изолята для тестируемости.
///
/// Порядок работы:
/// 1. проверяет флаг «Фоновая синхронизация» в настройках;
/// 2. проверяет наличие сети;
/// 3. инициализирует локальную БД (Drift);
/// 4. восстанавливает сессию и при необходимости продлевает `access_token`;
/// 5. синхронизирует карты с основным сервером (если авторизован);
/// 6. при включённом авто-бэкапе выгружает резервную копию на WebDAV.
class BackgroundSyncRunner {
  BackgroundSyncRunner({
    Future<bool> Function()? isEnabled,
    Future<bool> Function()? hasConnection,
    AuthService Function()? authFactory,
  }) : _isEnabled = isEnabled ?? _readEnabledFlag,
       _hasConnection = hasConnection ?? _checkConnection,
       _authFactory = authFactory ?? AuthService.new;

  final Future<bool> Function() _isEnabled;
  final Future<bool> Function() _hasConnection;
  final AuthService Function() _authFactory;

  static Future<bool> _readEnabledFlag() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(kBackgroundSyncEnabledKey) ?? false;
  }

  static Future<bool> _checkConnection() async {
    final results = await Connectivity().checkConnectivity();
    return results.isNotEmpty && !results.contains(ConnectivityResult.none);
  }

  Future<BackgroundSyncOutcome> run() async {
    if (!await _isEnabled()) return BackgroundSyncOutcome.skippedDisabled;
    if (!await _hasConnection()) return BackgroundSyncOutcome.skippedOffline;

    await DatabaseService.instance.init();

    final auth = _authFactory();
    await auth.restore();

    var didSomething = false;

    if (auth.isLoggedIn) {
      // Продлеваем access_token, если он на исходе (иначе синк упадёт 401).
      await auth.ensureValidToken();
      await _syncWithServer(auth);
      didSomething = true;
    }

    // Резервное копирование WebDAV — если включено и есть сохранённый пароль.
    final backedUp = await _autoBackupWebDav(auth);
    didSomething = didSomething || backedUp;

    if (!didSomething) return BackgroundSyncOutcome.skippedNotConfigured;
    return BackgroundSyncOutcome.completed;
  }

  /// Синхронизация с основным сервером StorCard (карты, роли, шаринг).
  /// Полностью независима от WebDAV-бэкапа: другой протокол и хранилище
  /// конфигурации.
  Future<void> _syncWithServer(AuthService auth) async {
    final apiClient = ApiClient(auth);
    final sync = SyncService(
      dbService: DatabaseService.instance,
      api: CardApi(apiClient),
      auth: auth,
    );
    try {
      await sync.sync();
    } finally {
      sync.dispose();
    }
  }

  /// Автономный WebDAV-бэкап (резервное копирование, без шаринга).
  /// Отдельный от серверной синхронизации механизм: своя конфигурация в
  /// защищённом хранилище и свой пароль шифрования.
  Future<bool> _autoBackupWebDav(AuthService auth) async {
    final storage = SecureStorageService.instance;
    final config = await storage.loadWebDavConfig();
    if (config == null || !config.isConfigured || !config.autoBackupEnabled) {
      return false;
    }

    final password = await storage.loadWebDavBackupPassword();
    if (password == null || password.isEmpty) return false;

    final service = WebDavBackupService(
      storage: storage,
      repository: CardRepository(DatabaseService.instance),
      auth: auth,
    );
    await service.loadConfig();
    return service.autoBackupIfDue(password: password);
  }
}
