import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:storcard_client/data/services/background_sync.dart';
import 'package:storcard_client/data/services/background_worker.dart';

/// Фейковый планировщик — реальный WorkManager недоступен в unit-тестах.
class FakeScheduler implements BackgroundTaskScheduler {
  FakeScheduler({this.supported = true});

  final bool supported;
  int initializeCalls = 0;
  int registerCalls = 0;
  int cancelCalls = 0;
  int runOnceCalls = 0;

  @override
  bool get isSupported => supported;

  @override
  Future<void> initialize() async => initializeCalls++;

  @override
  Future<void> registerPeriodic() async => registerCalls++;

  @override
  Future<void> cancel() async => cancelCalls++;

  @override
  Future<void> runOnce() async => runOnceCalls++;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('BackgroundSyncSettings', () {
    test('по умолчанию фоновая синхронизация выключена', () async {
      final scheduler = FakeScheduler();
      final settings = BackgroundSyncSettings(scheduler: scheduler);
      await settings.load();

      expect(settings.enabled, isFalse);
      expect(scheduler.registerCalls, 0);
    });

    test('включение сохраняет флаг и регистрирует задачу', () async {
      final scheduler = FakeScheduler();
      final settings = BackgroundSyncSettings(scheduler: scheduler);
      await settings.load();

      await settings.setEnabled(true);

      expect(settings.enabled, isTrue);
      expect(scheduler.registerCalls, 1);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(kBackgroundSyncEnabledKey), isTrue);
    });

    test('выключение отменяет задачу', () async {
      final scheduler = FakeScheduler();
      final settings = BackgroundSyncSettings(scheduler: scheduler);
      await settings.load();
      await settings.setEnabled(true);

      await settings.setEnabled(false);

      expect(settings.enabled, isFalse);
      expect(scheduler.cancelCalls, 1);
    });

    test('load читает сохранённый флаг', () async {
      SharedPreferences.setMockInitialValues({
        kBackgroundSyncEnabledKey: true,
      });
      final settings = BackgroundSyncSettings(scheduler: FakeScheduler());
      await settings.load();

      expect(settings.enabled, isTrue);
    });

    test('initializeScheduler восстанавливает задачу, если включено', () async {
      SharedPreferences.setMockInitialValues({
        kBackgroundSyncEnabledKey: true,
      });
      final scheduler = FakeScheduler();
      final settings = BackgroundSyncSettings(scheduler: scheduler);
      await settings.load();

      await settings.initializeScheduler();

      expect(scheduler.initializeCalls, 1);
      expect(scheduler.registerCalls, 1);
    });

    test('initializeScheduler не регистрирует задачу, если выключено', () async {
      final scheduler = FakeScheduler();
      final settings = BackgroundSyncSettings(scheduler: scheduler);
      await settings.load();

      await settings.initializeScheduler();

      expect(scheduler.initializeCalls, 1);
      expect(scheduler.registerCalls, 0);
    });

    test('runNow ставит разовую задачу', () async {
      final scheduler = FakeScheduler();
      final settings = BackgroundSyncSettings(scheduler: scheduler);
      await settings.load();

      await settings.runNow();

      expect(scheduler.runOnceCalls, 1);
    });
  });

  group('BackgroundSyncRunner', () {
    test('пропускает работу, если фоновая синхронизация выключена', () async {
      final runner = BackgroundSyncRunner(
        isEnabled: () async => false,
        hasConnection: () async => true,
      );

      expect(await runner.run(), BackgroundSyncOutcome.skippedDisabled);
    });

    test('пропускает работу без подключения к сети', () async {
      final runner = BackgroundSyncRunner(
        isEnabled: () async => true,
        hasConnection: () async => false,
      );

      expect(await runner.run(), BackgroundSyncOutcome.skippedOffline);
    });
  });
}
