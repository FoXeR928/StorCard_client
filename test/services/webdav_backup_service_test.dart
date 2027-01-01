import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:storcard_client/data/local/app_database.dart';
import 'package:storcard_client/data/local/database_service.dart';
import 'package:storcard_client/data/models/webdav_config.dart';
import 'package:storcard_client/data/remote/webdav_client.dart';
import 'package:storcard_client/data/services/auth_service.dart';
import 'package:storcard_client/data/services/backup_service.dart';
import 'package:storcard_client/data/services/card_repository.dart';
import 'package:storcard_client/data/services/secure_storage_service.dart';
import 'package:storcard_client/data/services/webdav_backup_service.dart';

class MockAuth extends Mock implements AuthService {}

typedef _Responder =
    ResponseBody Function(RequestOptions options, List<int> body);

/// Фейковый HTTP-адаптер Dio: запоминает все запросы и тела, позволяет
/// проверить, что клиент не отправляет MKCOL.
class _FakeHttpAdapter implements HttpClientAdapter {
  _FakeHttpAdapter(this.responder);

  _Responder responder;
  final List<RequestOptions> requests = [];
  final List<List<int>> requestBodies = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final body = <int>[];
    if (requestStream != null) {
      await for (final chunk in requestStream) {
        body.addAll(chunk);
      }
    }
    requests.add(options);
    requestBodies.add(body);
    return responder(options, body);
  }

  @override
  void close({bool force = false}) {}

  bool get hasMkcol => requests.any((r) => r.method.toUpperCase() == 'MKCOL');
}

ResponseBody _xmlResponse(String text, int statusCode) =>
    ResponseBody.fromString(
      text,
      statusCode,
      headers: {
        Headers.contentTypeHeader: ['application/xml; charset=utf-8'],
      },
    );

ResponseBody _statusResponse(int statusCode, {List<int>? bytes}) {
  if (bytes != null) {
    return ResponseBody.fromBytes(
      bytes,
      statusCode,
      headers: {
        Headers.contentTypeHeader: ['application/octet-stream'],
      },
    );
  }
  return ResponseBody.fromString('', statusCode);
}

const String _folderNotFoundMessage =
    'Папка не найдена на сервере. Создайте её вручную или измените путь';

const WebDavConfig _config = WebDavConfig(
  serverUrl: 'https://cloud.example.com/remote.php/dav/files/user',
  username: 'user',
  password: 'secret',
  remotePath: 'Backup/Storcard',
);

WebDavClient _buildClient(_FakeHttpAdapter adapter) {
  final dio = Dio();
  dio.httpClientAdapter = adapter;
  return WebDavClient(config: _config, dio: dio);
}

const String _listXml = '''
<?xml version="1.0" encoding="utf-8"?>
<d:multistatus xmlns:d="DAV:">
  <d:response>
    <d:href>/remote.php/dav/files/user/Backup/Storcard/</d:href>
    <d:propstat>
      <d:prop>
        <d:getlastmodified>Wed, 30 Dec 2026 10:00:00 GMT</d:getlastmodified>
        <d:resourcetype><d:collection/></d:resourcetype>
      </d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/remote.php/dav/files/user/Backup/Storcard/storcard_backup_old.storcard</d:href>
    <d:propstat>
      <d:prop>
        <d:getlastmodified>Mon, 29 Dec 2026 08:15:00 GMT</d:getlastmodified>
        <d:getcontentlength>100</d:getcontentlength>
        <d:resourcetype/>
      </d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/remote.php/dav/files/user/Backup/Storcard/my%20card.storcard</d:href>
    <d:propstat>
      <d:prop>
        <d:getlastmodified>Tue, 30 Dec 2026 09:30:00 GMT</d:getlastmodified>
        <d:getcontentlength>2048</d:getcontentlength>
        <d:resourcetype/>
      </d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/remote.php/dav/files/user/Backup/Storcard/Nested/</d:href>
    <d:propstat>
      <d:prop>
        <d:resourcetype><d:collection/></d:resourcetype>
      </d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
  <d:response>
    <d:href>/remote.php/dav/files/user/Backup/Storcard/readme.txt</d:href>
    <d:propstat>
      <d:prop>
        <d:getcontentlength>10</d:getcontentlength>
        <d:resourcetype/>
      </d:prop>
      <d:status>HTTP/1.1 200 OK</d:status>
    </d:propstat>
  </d:response>
</d:multistatus>
''';


void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WebDavClient', () {
    test('checkFolderExists: PROPFIND Depth 0, Basic Auth, без MKCOL', () async {
      final adapter = _FakeHttpAdapter(
        (options, body) => _xmlResponse(_listXml, 207),
      );
      final client = _buildClient(adapter);

      await client.checkFolderExists(_config.normalizedRemotePath);

      expect(adapter.requests.length, 1);
      final request = adapter.requests.single;
      expect(request.method.toUpperCase(), 'PROPFIND');
      expect(request.headers['Depth'] ?? request.headers['depth'], '0');
      expect(
        request.uri.path.endsWith('/remote.php/dav/files/user/Backup/Storcard/'),
        true,
      );
      expect(
        request.headers['Authorization'],
        'Basic ${base64Encode(utf8.encode('user:secret'))}',
      );
      expect(adapter.hasMkcol, false);
    });

    test('checkFolderExists: 404 и 409 дают WebDavFolderNotFoundException', () async {
      for (final status in [404, 409]) {
        final adapter = _FakeHttpAdapter(
          (options, body) => _statusResponse(status),
        );
        final client = _buildClient(adapter);

        await expectLater(
          client.checkFolderExists(_config.normalizedRemotePath),
          throwsA(
            isA<WebDavFolderNotFoundException>().having(
              (e) => e.message,
              'message',
              _folderNotFoundMessage,
            ),
          ),
        );
        expect(adapter.hasMkcol, false);
      }
    });

    test('checkFolderExists: 401 даёт ошибку авторизации', () async {
      final adapter = _FakeHttpAdapter(
        (options, body) => _statusResponse(401),
      );
      final client = _buildClient(adapter);

      WebDavException? caught;
      try {
        await client.checkFolderExists(_config.normalizedRemotePath);
      } on WebDavException catch (e) {
        caught = e;
      }

      expect(caught, isNotNull);
      expect(caught!.message, 'Неверный логин или пароль WebDAV');
      expect(caught, isNot(isA<WebDavFolderNotFoundException>()));
    });

    test('listFiles: парсит 207 multistatus и отбрасывает папки', () async {
      final adapter = _FakeHttpAdapter(
        (options, body) => _xmlResponse(_listXml, 207),
      );
      final client = _buildClient(adapter);

      final files = await client.listFiles(_config.normalizedRemotePath);

      final request = adapter.requests.single;
      expect(request.method.toUpperCase(), 'PROPFIND');
      expect(request.headers['Depth'] ?? request.headers['depth'], '1');
      expect(files.length, 3);

      final oldBackup = files.firstWhere(
        (f) => f.name == 'storcard_backup_old.storcard',
      );
      expect(oldBackup.size, 100);
      expect(oldBackup.isDirectory, false);
      expect(oldBackup.isBackupFile, true);
      expect(oldBackup.lastModified, DateTime.utc(2026, 12, 29, 8, 15));

      final spaced = files.firstWhere((f) => f.name == 'my card.storcard');
      expect(spaced.size, 2048);
      expect(spaced.lastModified, DateTime.utc(2026, 12, 30, 9, 30));

      final text = files.firstWhere((f) => f.name == 'readme.txt');
      expect(text.isBackupFile, false);

      expect(files.any((f) => f.name == 'Nested'), false);
      expect(adapter.hasMkcol, false);
    });

    test('uploadFile: PUT с данными, без MKCOL', () async {
      final adapter = _FakeHttpAdapter(
        (options, body) => _statusResponse(201),
      );
      final client = _buildClient(adapter);
      final data = Uint8List.fromList([1, 2, 3, 4]);

      await client.uploadFile(
        folderPath: _config.normalizedRemotePath,
        fileName: 'storcard_backup_test.storcard',
        data: data,
      );

      final request = adapter.requests.single;
      expect(request.method.toUpperCase(), 'PUT');
      expect(
        request.uri.path.endsWith(
          '/Backup/Storcard/storcard_backup_test.storcard',
        ),
        true,
      );
      expect(adapter.requestBodies.single, data);
      expect(adapter.hasMkcol, false);
    });

    test('uploadFile: 404 превращается в ошибку отсутствующей папки', () async {
      final adapter = _FakeHttpAdapter(
        (options, body) => _statusResponse(404),
      );
      final client = _buildClient(adapter);

      await expectLater(
        client.uploadFile(
          folderPath: _config.normalizedRemotePath,
          fileName: 'storcard_backup_test.storcard',
          data: Uint8List.fromList([1, 2, 3]),
        ),
        throwsA(
          isA<WebDavFolderNotFoundException>().having(
            (e) => e.message,
            'message',
            _folderNotFoundMessage,
          ),
        ),
      );
      expect(adapter.hasMkcol, false);
    });

    test('downloadFile: возвращает байты по GET', () async {
      final adapter = _FakeHttpAdapter(
        (options, body) => _statusResponse(200, bytes: [9, 8, 7]),
      );
      final client = _buildClient(adapter);

      final result = await client.downloadFile(
        folderPath: _config.normalizedRemotePath,
        fileName: 'storcard_backup_test.storcard',
      );

      expect(result, [9, 8, 7]);
      expect(adapter.requests.single.method.toUpperCase(), 'GET');
    });

    test('downloadFile: 404 даёт ошибку «файл не найден»', () async {
      final adapter = _FakeHttpAdapter(
        (options, body) => _statusResponse(404),
      );
      final client = _buildClient(adapter);

      await expectLater(
        client.downloadFile(
          folderPath: _config.normalizedRemotePath,
          fileName: 'missing.storcard',
        ),
        throwsA(
          isA<WebDavException>().having(
            (e) => e.message,
            'message',
            'Файл не найден на сервере: missing.storcard',
          ),
        ),
      );
    });
  });


  group('WebDavBackupService', () {
    late AppDatabase db;
    late CardRepository repo;
    late SecureStorageService storage;
    late MockAuth auth;
    late _FakeHttpAdapter adapter;
    late WebDavBackupService service;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      DatabaseService.instance.overrideForTest(db);
      repo = CardRepository(DatabaseService.instance);
      storage = SecureStorageService(backend: InMemorySecureStorageBackend());
      auth = MockAuth();
      when(() => auth.username).thenReturn('user1');
      adapter = _FakeHttpAdapter((options, body) => _statusResponse(404));
      service = WebDavBackupService(
        storage: storage,
        repository: repo,
        auth: auth,
        clientFactory: (config) {
          final dio = Dio();
          dio.httpClientAdapter = adapter;
          return WebDavClient(config: config, dio: dio);
        },
      );
    });

    tearDown(() async {
      service.dispose();
      await db.close();
    });

    test('saveConfig сохраняет конфигурацию в защищённом хранилище', () async {
      final error = await service.saveConfig(_config);

      expect(error, isNull);
      expect(service.config, _config);
      expect(service.isConfigured, true);
      expect(await storage.loadWebDavConfig(), _config);
    });

    test('saveConfig отклоняет невалидный URL и не сохраняет его', () async {
      const invalid = WebDavConfig(
        serverUrl: 'cloud.example.com',
        username: 'user',
        password: 'secret',
      );

      final error = await service.saveConfig(invalid);

      expect(error, 'Укажите корректный URL WebDAV (http:// или https://)');
      expect(service.config, isNull);
      expect(await storage.loadWebDavConfig(), isNull);
    });

    test('loadConfig восстанавливает сохранённую конфигурацию', () async {
      await storage.saveWebDavConfig(_config);
      final fresh = WebDavBackupService(
        storage: storage,
        repository: repo,
        auth: auth,
      );

      await fresh.loadConfig();

      expect(fresh.config, _config);
      expect(fresh.isConfigured, true);
      fresh.dispose();
    });

    test('testConnection: успешная проверка папки без MKCOL', () async {
      adapter.responder = (options, body) => _xmlResponse(_listXml, 207);
      await service.saveConfig(_config);

      final error = await service.testConnection(_config);

      expect(error, isNull);
      expect(service.error, isNull);
      expect(adapter.requests.single.method.toUpperCase(), 'PROPFIND');
      final request = adapter.requests.single;
      expect(request.headers['Depth'] ?? request.headers['depth'], '0');
      expect(adapter.hasMkcol, false);
    });

    test('testConnection: 404 возвращает понятную ошибку папки', () async {
      adapter.responder = (options, body) => _statusResponse(404);

      final error = await service.testConnection(_config);

      expect(error, _folderNotFoundMessage);
      expect(service.error, _folderNotFoundMessage);
      expect(adapter.hasMkcol, false);
    });

    test('testConnection: 401 возвращает ошибку авторизации', () async {
      adapter.responder = (options, body) => _statusResponse(401);

      final error = await service.testConnection(_config);

      expect(error, 'Неверный логин или пароль WebDAV');
      final request = adapter.requests.single;
      expect(request.headers['Depth'] ?? request.headers['depth'], '0');
      expect(adapter.hasMkcol, false);
    });


    test('backupNow: шифрует карты, загружает PUT, обновляет lastBackupAt', () async {
      await repo.createCard(
        name: 'Пятёрочка',
        barcode: '1234567890',
        codeType: 'ean13',
        ownerLogin: 'user1',
        about: 'Скидка 5%',
      );
      await service.saveConfig(_config);
      adapter.responder = (options, body) => _statusResponse(201);

      final error = await service.backupNow(backupPassword: 'pass1234');

      expect(error, isNull);
      final putIndex = adapter.requests.indexWhere(
        (r) => r.method.toUpperCase() == 'PUT',
      );
      expect(putIndex, isNot(-1));
      expect(adapter.hasMkcol, false);

      final putRequest = adapter.requests[putIndex];
      expect(
        putRequest.uri.path,
        contains('/Backup/Storcard/storcard_backup_'),
      );
      expect(putRequest.uri.path.endsWith('.storcard'), true);

      final uploaded = Uint8List.fromList(adapter.requestBodies[putIndex]);
      final parsed = BackupService.instance.parseBackupPayload(
        bytes: uploaded,
        password: 'pass1234',
      );
      expect(parsed, isNotNull);
      expect(parsed!.length, 1);
      expect(parsed.single.name, 'Пятёрочка');
      expect(parsed.single.barcode, '1234567890');
      expect(parsed.single.about, 'Скидка 5%');
      expect(parsed.single.codeType, 'ean13');

      expect(service.lastBackupFileName, startsWith('storcard_backup_'));
      expect(service.lastBackupFileName, endsWith('.storcard'));
      expect(service.config!.lastBackupAt, isNotNull);
      final stored = await storage.loadWebDavConfig();
      expect(stored!.lastBackupAt, isNotNull);
    });

    test('backupNow: расшаренные чужие карты не попадают в бэкап', () async {
      await repo.createCard(
        name: 'Моя',
        barcode: '111',
        codeType: 'code128',
        ownerLogin: 'user1',
      );
      // Карта, которой со мной поделились: локальный владелец — я, но
      // реальный владелец на сервере — другой пользователь.
      await db
          .into(db.cardsTable)
          .insert(
            CardsTableCompanion.insert(
              name: 'Чужая',
              barcode: '222',
              ownerLogin: const Value('user1'),
              serverOwnerLogin: const Value('other'),
              isDirty: const Value(false),
              pendingDelete: const Value(false),
            ),
          );
      await service.saveConfig(_config);
      adapter.responder = (options, body) => _statusResponse(201);

      final error = await service.backupNow(backupPassword: 'pass1234');

      expect(error, isNull);
      final putIndex = adapter.requests.indexWhere(
        (r) => r.method.toUpperCase() == 'PUT',
      );
      expect(putIndex, isNot(-1));
      final uploaded = Uint8List.fromList(adapter.requestBodies[putIndex]);
      final parsed = BackupService.instance.parseBackupPayload(
        bytes: uploaded,
        password: 'pass1234',
      );
      expect(parsed, isNotNull);
      expect(parsed!.length, 1);
      expect(parsed.single.name, 'Моя');
    });

    test('backupNow: при 404 папка не создаётся и дата не меняется', () async {
      await service.saveConfig(_config);
      adapter.responder = (options, body) => _statusResponse(404);

      final error = await service.backupNow(backupPassword: 'pass1234');

      expect(error, _folderNotFoundMessage);
      expect(service.error, _folderNotFoundMessage);
      expect(service.config!.lastBackupAt, isNull);
      expect(adapter.hasMkcol, false);
    });

    test('backupNow: требует сохранённую конфигурацию', () async {
      final error = await service.backupNow(backupPassword: 'pass1234');

      expect(error, 'Сначала настройте и сохраните WebDAV');
      expect(adapter.requests, isEmpty);
    });

    test('listBackups: фильтрует .storcard и сортирует по дате', () async {
      await service.saveConfig(_config);
      adapter.responder = (options, body) => _xmlResponse(_listXml, 207);

      final error = await service.listBackups();

      expect(error, isNull);
      expect(service.backups.length, 2);
      expect(service.backups.first.name, 'my card.storcard');
      expect(service.backups.last.name, 'storcard_backup_old.storcard');
      final request = adapter.requests.single;
      expect(request.headers['Depth'] ?? request.headers['depth'], '1');
      expect(adapter.hasMkcol, false);
    });

    test('listBackups: 404 возвращает ошибку папки и пустой список', () async {
      await service.saveConfig(_config);
      adapter.responder = (options, body) => _statusResponse(404);

      final error = await service.listBackups();

      expect(error, _folderNotFoundMessage);
      expect(service.backups, isEmpty);
      expect(adapter.hasMkcol, false);
    });

    test('listBackups: без настроек возвращает сообщение', () async {
      final error = await service.listBackups();

      expect(error, 'WebDAV не настроен');
      expect(adapter.requests, isEmpty);
    });


    test('restoreBackup: скачивает, расшифровывает и импортирует карты', () async {
      final now = DateTime(2026, 12, 30, 12);
      final sourceCards = [
        Cards(
          id: 1,
          serverId: 'srv-1',
          name: 'Пятёрочка',
          about: 'Скидка 5%',
          barcode: '1234567890',
          image: null,
          codeType: 'ean13',
          ownerLogin: 'user1',
          serverOwnerLogin: 'user1',
          isFavorite: true,
          isDirty: false,
          pendingDelete: false,
          createdAt: now,
          updatedAt: now,
        ),
      ];
      final payload = BackupService.instance.createBackupPayload(
        cards: sourceCards,
        password: 'pass1234',
      );
      await service.saveConfig(_config);
      adapter.responder = (options, body) =>
          _statusResponse(200, bytes: payload.toList());

      final error = await service.restoreBackup(
        fileName: 'storcard_backup_test.storcard',
        backupPassword: 'pass1234',
      );

      expect(error, isNull);
      final result = service.lastImportResult;
      expect(result, isNotNull);
      expect(result!.inserted, 1);
      expect(result.updated, 0);
      expect(result.skipped, 0);

      final cards = await db.select(db.cardsTable).get();
      expect(cards.length, 1);
      expect(cards.single.name, 'Пятёрочка');
      expect(cards.single.barcode, '1234567890');
      expect(cards.single.ownerLogin, 'user1');
      expect(cards.single.isFavorite, true);
      expect(adapter.requests.single.method.toUpperCase(), 'GET');
      expect(adapter.hasMkcol, false);
    });

    test('restoreBackup: неверный пароль возвращает ошибку', () async {
      final payload = BackupService.instance.createBackupPayload(
        cards: const [],
        password: 'pass1234',
      );
      await service.saveConfig(_config);
      adapter.responder = (options, body) =>
          _statusResponse(200, bytes: payload.toList());

      final error = await service.restoreBackup(
        fileName: 'storcard_backup_test.storcard',
        backupPassword: 'wrong',
      );

      expect(error, 'Неверный пароль или файл резервной копии повреждён');
      expect(service.lastImportResult, isNull);
      expect(await db.select(db.cardsTable).get(), isEmpty);
      expect(adapter.hasMkcol, false);
    });
  });
}

