import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:provider/provider.dart';
import 'package:storcard_client/data/models/webdav_config.dart';
import 'package:storcard_client/data/models/webdav_file_info.dart';
import 'package:storcard_client/data/services/webdav_backup_service.dart';
import 'package:storcard_client/views/settings/pages/webdav_backup_page.dart';

class MockWebDavBackupService extends Mock implements WebDavBackupService {
  @override
  void addListener(VoidCallback listener) {}

  @override
  void removeListener(VoidCallback listener) {}
}

void main() {
  late MockWebDavBackupService service;

  setUpAll(() {
    registerFallbackValue(
      const WebDavConfig(serverUrl: '', username: '', password: ''),
    );
  });

  setUp(() {
    service = MockWebDavBackupService();
  });

  void stubService({
    WebDavConfig? config,
    bool busy = false,
    bool loadingBackups = false,
    String? error,
    List<WebDavFileInfo> backups = const <WebDavFileInfo>[],
  }) {
    when(() => service.config).thenReturn(config);
    when(() => service.isConfigured).thenReturn(config?.isConfigured ?? false);
    when(() => service.busy).thenReturn(busy);
    when(() => service.loadingBackups).thenReturn(loadingBackups);
    when(() => service.error).thenReturn(error);
    when(() => service.backups).thenReturn(backups);
    when(() => service.lastImportResult).thenReturn(null);
    when(() => service.lastBackupFileName).thenReturn(null);
    when(() => service.loadConfig()).thenAnswer((_) async {});
    when(() => service.listBackups()).thenAnswer((_) async => null);
  }

  Future<void> pumpPage(WidgetTester tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 1600));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      ChangeNotifierProvider<WebDavBackupService>.value(
        value: service,
        child: const MaterialApp(home: WebDavBackupPage()),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('показывает форму настроек и целевую папку по умолчанию', (
    tester,
  ) async {
    stubService();
    await pumpPage(tester);

    expect(find.text('URL WebDAV'), findsOneWidget);
    expect(find.text('Логин'), findsOneWidget);
    expect(find.text('Пароль'), findsOneWidget);
    expect(find.text('Целевая папка'), findsOneWidget);
    expect(find.text(WebDavConfig.defaultRemotePath), findsWidgets);
    expect(find.text('Проверить подключение'), findsOneWidget);
    expect(find.text('Сохранить настройки'), findsOneWidget);
    expect(find.text('Создать резервную копию сейчас'), findsOneWidget);
    expect(
      find.text('Сначала сохраните настройки подключения к WebDAV.'),
      findsOneWidget,
    );
  });

  testWidgets('валидирует обязательные поля перед сохранением', (tester) async {
    stubService();
    await pumpPage(tester);

    await tester.tap(find.text('Сохранить настройки'));
    await tester.pumpAndSettle();

    expect(find.text('Укажите URL WebDAV'), findsOneWidget);
    expect(find.text('Укажите логин'), findsOneWidget);
    expect(find.text('Укажите пароль'), findsOneWidget);
    verifyNever(() => service.saveConfig(any()));
  });

  testWidgets('показывает ошибку, если папка не найдена на сервере', (
    tester,
  ) async {
    const message =
        'Папка не найдена на сервере. Создайте её вручную или измените путь';
    stubService();
    when(() => service.testConnection(any())).thenAnswer((_) async => message);

    await pumpPage(tester);

    final fields = find.byType(TextFormField);
    await tester.enterText(fields.at(0), 'https://cloud.example.com/dav');
    await tester.enterText(fields.at(1), 'user');
    await tester.enterText(fields.at(2), 'secret');

    await tester.tap(find.text('Проверить подключение'));
    await tester.pumpAndSettle();

    expect(find.text(message), findsOneWidget);
    verify(() => service.testConnection(any())).called(1);
  });

  testWidgets('сохраняет настройки и запрашивает список копий', (tester) async {
    stubService();
    when(() => service.saveConfig(any())).thenAnswer((_) async => null);

    await pumpPage(tester);

    final fields = find.byType(TextFormField);
    await tester.enterText(
      fields.at(0),
      'https://cloud.example.com/remote.php/dav/files/user/',
    );
    await tester.enterText(fields.at(1), 'user');
    await tester.enterText(fields.at(2), 'secret');

    await tester.tap(find.text('Сохранить настройки'));
    await tester.pumpAndSettle();

    final captured = verify(
      () => service.saveConfig(captureAny()),
    ).captured;
    final config = captured.single as WebDavConfig;
    expect(
      config.normalizedServerUrl,
      'https://cloud.example.com/remote.php/dav/files/user',
    );
    expect(config.username, 'user');
    expect(config.password, 'secret');
    expect(config.normalizedRemotePath, 'Backup/Storcard');

    verify(() => service.listBackups()).called(1);
    expect(find.text('Настройки WebDAV сохранены'), findsOneWidget);
  });

  testWidgets('показывает удалённые копии и открывает подтверждение', (
    tester,
  ) async {
    final config = WebDavConfig(
      serverUrl: 'https://cloud.example.com/remote.php/dav/files/user',
      username: 'user',
      password: 'secret',
      lastBackupAt: DateTime(2026, 12, 30, 14, 30),
    );
    final file = WebDavFileInfo(
      name: 'storcard_backup_2026-12-30.storcard',
      href: '/dav/Backup/Storcard/storcard_backup_2026-12-30.storcard',
      size: 2048,
      lastModified: DateTime(2026, 12, 30, 14, 30),
    );
    stubService(config: config, backups: [file]);

    await pumpPage(tester);

    expect(find.text(file.name), findsOneWidget);
    expect(find.text('Найдено копий: 1'), findsOneWidget);
    expect(find.text('Восстановить'), findsOneWidget);
    expect(find.textContaining('2.0 КБ'), findsOneWidget);

    await tester.tap(find.text('Восстановить'));
    await tester.pumpAndSettle();

    expect(find.text('Восстановить копию?'), findsOneWidget);

    await tester.tap(find.text('Отмена'));
    await tester.pumpAndSettle();

    verifyNever(
      () => service.restoreBackup(
        fileName: 'storcard_backup_2026-12-30.storcard',
        backupPassword: 'pass1234',
      ),
    );
  });

  testWidgets('показывает ошибку сервиса в баннере', (tester) async {
    const message =
        'Папка не найдена на сервере. Создайте её вручную или измените путь';
    final config = WebDavConfig(
      serverUrl: 'https://cloud.example.com/remote.php/dav/files/user',
      username: 'user',
      password: 'secret',
      lastBackupAt: DateTime(2026, 12, 30, 14, 30),
    );
    stubService(config: config, error: message);

    await pumpPage(tester);

    expect(find.text(message), findsOneWidget);
  });
}

