import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:workmanager/workmanager.dart';

import 'background_worker.dart';

/// Абстракция над планировщиком фоновых задач.
///
/// Позволяет подменять реализацию в тестах: реальный WorkManager недоступен
/// в unit-тестах (нет платформенных каналов).
abstract class BackgroundTaskScheduler {
  /// Поддерживает ли текущая платформа фоновые задачи.
  bool get isSupported;

  /// Инициализирует планировщик (регистрирует `callbackDispatcher`).
  Future<void> initialize();

  /// Регистрирует периодическую задачу синхронизации.
  Future<void> registerPeriodic();

  /// Отменяет зарегистрированную периодическую задачу.
  Future<void> cancel();

  /// Ставит разовую задачу «прямо сейчас» (для отладки/проверки).
  Future<void> runOnce();
}

/// Реализация поверх пакета `workmanager` (Android/iOS).
///
/// На Android WorkManager гарантирует минимальный интервал 15 минут.
class WorkmanagerScheduler implements BackgroundTaskScheduler {
  static const String periodicUniqueName = 'storcard.background.sync.periodic';
  static const String oneOffUniqueName = 'storcard.background.sync.now';
  static const String taskName = 'storcard.background.sync';

  /// Интервал периодической задачи (минимум для Android — 15 минут).
  static const Duration frequency = Duration(minutes: 15);

  @override
  bool get isSupported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  @override
  Future<void> initialize() async {
    if (!isSupported) return;
    await Workmanager().initialize(backgroundSyncDispatcher);
  }

  @override
  Future<void> registerPeriodic() async {
    if (!isSupported) return;
    await Workmanager().registerPeriodicTask(
      periodicUniqueName,
      taskName,
      frequency: frequency,
      // Запускаем только при наличии сети — экономит батарею и трафик.
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }

  @override
  Future<void> cancel() async {
    if (!isSupported) return;
    await Workmanager().cancelByUniqueName(periodicUniqueName);
  }

  @override
  Future<void> runOnce() async {
    if (!isSupported) return;
    await Workmanager().registerOneOffTask(
      oneOffUniqueName,
      taskName,
      constraints: Constraints(networkType: NetworkType.connected),
    );
  }
}

/// Настройка «Фоновая синхронизация»: персист флага в [SharedPreferences]
/// и управление регистрацией периодической задачи в планировщике.
class BackgroundSyncSettings extends ChangeNotifier {
  BackgroundSyncSettings({BackgroundTaskScheduler? scheduler})
    : _scheduler = scheduler ?? WorkmanagerScheduler();

  final BackgroundTaskScheduler _scheduler;

  bool _enabled = false;
  bool get enabled => _enabled;

  /// Доступна ли фоновая работа на текущей платформе.
  bool get isSupported => _scheduler.isSupported;

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _enabled = p.getBool(kBackgroundSyncEnabledKey) ?? false;
    notifyListeners();
  }

  /// Инициализирует планировщик и, если фоновая работа включена,
  /// восстанавливает регистрацию периодической задачи (например, после
  /// перезапуска приложения).
  Future<void> initializeScheduler() async {
    await _scheduler.initialize();
    if (_enabled) await _scheduler.registerPeriodic();
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;

    final p = await SharedPreferences.getInstance();
    await p.setBool(kBackgroundSyncEnabledKey, value);
    notifyListeners();

    if (value) {
      await _scheduler.registerPeriodic();
    } else {
      await _scheduler.cancel();
    }
  }

  /// Немедленный разовый прогон — для отладки и проверки на устройстве.
  Future<void> runNow() => _scheduler.runOnce();
}
