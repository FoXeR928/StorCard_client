import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../models/webdav_config.dart';
import '../models/webdav_file_info.dart';

/// Ошибка WebDAV с понятным пользователю текстом.
class WebDavException implements Exception {
  const WebDavException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Папка резервных копий не найдена на сервере.
///
/// Приложение принципиально не создаёт папки автоматически (`MKCOL`):
/// пользователь должен создать её вручную или изменить путь.
class WebDavFolderNotFoundException extends WebDavException {
  const WebDavFolderNotFoundException([
    super.message =
        'Папка не найдена на сервере. Создайте её вручную или измените путь',
  ]);
}

/// Минимальный WebDAV-клиент (RFC 4918) поверх Dio.
///
/// Поддерживает только операции, необходимые для резервного копирования:
/// проверку папки, список файлов, загрузку и скачивание.
/// Метод `MKCOL` не используется никогда: целевая папка должна существовать.
class WebDavClient {
  WebDavClient({required WebDavConfig config, Dio? dio}) : _dio = dio ?? Dio() {
    final credentials = base64Encode(
      utf8.encode('${config.username}:${config.password}'),
    );
    _dio.options
      ..baseUrl = config.normalizedServerUrl
      ..connectTimeout = const Duration(seconds: 15)
      ..receiveTimeout = const Duration(seconds: 30)
      ..headers['Authorization'] = 'Basic $credentials';
  }

  final Dio _dio;

  /// Проверяет, что целевая папка существует и доступна пользователю.
  ///
  /// Выполняет `PROPFIND` с `Depth: 0`. При ответе 404 или 409 выбрасывает
  /// [WebDavFolderNotFoundException]. Папка при этом не создаётся.
  Future<void> checkFolderExists(String folderPath) async {
    final response = await _request(
      'PROPFIND',
      _folderPath(folderPath),
      headers: const {'Depth': '0'},
      responseType: ResponseType.plain,
    );
    _ensureSuccess(response, folderMissingOnNotFound: true);
  }

  /// Возвращает список файлов в папке (`PROPFIND`, `Depth: 1`).
  ///
  /// Папки (collection) в результат не попадают.
  Future<List<WebDavFileInfo>> listFiles(String folderPath) async {
    final response = await _request(
      'PROPFIND',
      _folderPath(folderPath),
      headers: const {'Depth': '1'},
      responseType: ResponseType.plain,
    );
    _ensureSuccess(response, folderMissingOnNotFound: true);

    final body = response.data;
    if (body is! String || body.trim().isEmpty) return <WebDavFileInfo>[];
    return _parseMultiStatus(body).where((f) => !f.isDirectory).toList();
  }

  /// Загружает файл в папку методом `PUT`.
  ///
  /// Если папка отсутствует (404/409), выбрасывает
  /// [WebDavFolderNotFoundException] без попыток создать её.
  Future<void> uploadFile({
    required String folderPath,
    required String fileName,
    required Uint8List data,
  }) async {
    final response = await _request(
      'PUT',
      _filePath(folderPath, fileName),
      // Поток байтов отправляется «как есть» на любой платформе.
      data: Stream<Uint8List>.value(data),
      headers: {
        'Content-Type': 'application/octet-stream',
        'Content-Length': data.length.toString(),
      },
      responseType: ResponseType.plain,
    );
    _ensureSuccess(response, folderMissingOnNotFound: true);
  }

  /// Скачивает файл из папки методом `GET`.
  Future<Uint8List> downloadFile({
    required String folderPath,
    required String fileName,
  }) async {
    final response = await _request(
      'GET',
      _filePath(folderPath, fileName),
      responseType: ResponseType.bytes,
    );

    _ensureSuccess(
      response,
      folderMissingOnNotFound: false,
      notFoundMessage: 'Файл не найден на сервере: $fileName',
    );

    final data = response.data;
    if (data is Uint8List) return data;
    if (data is List<int>) return Uint8List.fromList(data);
    if (data is String) return Uint8List.fromList(utf8.encode(data));
    return Uint8List(0);
  }

  // --- Внутренние помощники ---

  Future<Response<dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? headers,
    Object? data,
    ResponseType responseType = ResponseType.plain,
  }) async {
    try {
      return await _dio.request<dynamic>(
        path,
        data: data,
        options: Options(
          method: method,
          headers: headers,
          responseType: responseType,
          // Статусы обрабатываем сами, чтобы вернуть понятные ошибки.
          validateStatus: (_) => true,
        ),
      );
    } on DioException catch (e) {
      throw _mapDioException(e);
    }
  }

  String _folderPath(String folderPath) =>
      _encodePath(folderPath, trailingSlash: true);

  String _filePath(String folderPath, String fileName) {
    final folder = _encodePath(folderPath, trailingSlash: false);
    final name = Uri.encodeComponent(fileName);
    if (folder == '/') return '/$name';
    return '$folder/$name';
  }

  String _encodePath(String path, {required bool trailingSlash}) {
    final segments = path
        .trim()
        .replaceAll('\\', '/')
        .split('/')
        .where((s) => s.isNotEmpty)
        .map(Uri.encodeComponent)
        .join('/');
    if (segments.isEmpty) return '/';
    return trailingSlash ? '/$segments/' : '/$segments';
  }

  void _ensureSuccess(
    Response<dynamic> response, {
    required bool folderMissingOnNotFound,
    String? notFoundMessage,
  }) {
    final status = response.statusCode ?? 0;
    if (status >= 200 && status < 300) return;
    throw _statusException(
      status,
      folderMissingOnNotFound: folderMissingOnNotFound,
      notFoundMessage: notFoundMessage,
    );
  }

  WebDavException _statusException(
    int status, {
    required bool folderMissingOnNotFound,
    String? notFoundMessage,
  }) {
    if (status == 409 || (status == 404 && folderMissingOnNotFound)) {
      return const WebDavFolderNotFoundException();
    }
    if (status == 404) {
      return WebDavException(notFoundMessage ?? 'Ресурс не найден на сервере');
    }
    if (status == 401 || status == 403) {
      return const WebDavException('Неверный логин или пароль WebDAV');
    }
    return WebDavException('Ошибка WebDAV (HTTP $status)');
  }

  WebDavException _mapDioException(DioException e) {
    final status = e.response?.statusCode;
    if (status != null) {
      return _statusException(status, folderMissingOnNotFound: true);
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.sendTimeout ||
        e.type == DioExceptionType.receiveTimeout) {
      return const WebDavException(
        'Сервер WebDAV не отвечает. Проверьте соединение и повторите попытку',
      );
    }
    return const WebDavException(
      'Не удалось подключиться к WebDAV-серверу. Проверьте URL и соединение',
    );
  }

  static final RegExp _responseRegExp = RegExp(
    r'<(?:[A-Za-z0-9._-]+:)?response\b[^>]*>(.*?)</(?:[A-Za-z0-9._-]+:)?response>',
    dotAll: true,
    caseSensitive: false,
  );
  static final RegExp _hrefRegExp = RegExp(
    r'<(?:[A-Za-z0-9._-]+:)?href\b[^>]*>(.*?)</(?:[A-Za-z0-9._-]+:)?href>',
    dotAll: true,
    caseSensitive: false,
  );
  static final RegExp _sizeRegExp = RegExp(
    r'<(?:[A-Za-z0-9._-]+:)?getcontentlength\b[^>]*>(.*?)</(?:[A-Za-z0-9._-]+:)?getcontentlength>',
    dotAll: true,
    caseSensitive: false,
  );
  static final RegExp _modifiedRegExp = RegExp(
    r'<(?:[A-Za-z0-9._-]+:)?getlastmodified\b[^>]*>(.*?)</(?:[A-Za-z0-9._-]+:)?getlastmodified>',
    dotAll: true,
    caseSensitive: false,
  );
  static final RegExp _collectionRegExp = RegExp(
    r'<(?:[A-Za-z0-9._-]+:)?collection\b',
    caseSensitive: false,
  );

  List<WebDavFileInfo> _parseMultiStatus(String xml) {
    final files = <WebDavFileInfo>[];

    for (final match in _responseRegExp.allMatches(xml)) {
      final block = match.group(1) ?? '';
      final rawHref = _hrefRegExp.firstMatch(block)?.group(1)?.trim() ?? '';
      if (rawHref.isEmpty) continue;

      final href = _unescapeXml(rawHref);
      final isDirectory =
          _collectionRegExp.hasMatch(block) || href.endsWith('/');

      final trimmed = href.endsWith('/')
          ? href.substring(0, href.length - 1)
          : href;
      final rawName = trimmed.split('/').last;
      if (rawName.isEmpty) continue;

      final sizeRaw = _sizeRegExp.firstMatch(block)?.group(1)?.trim();
      final size = sizeRaw == null ? null : int.tryParse(sizeRaw);

      files.add(
        WebDavFileInfo(
          name: _decodeComponent(rawName),
          href: href,
          size: size,
          lastModified: _parseDate(
            _modifiedRegExp.firstMatch(block)?.group(1)?.trim(),
          ),
          isDirectory: isDirectory,
        ),
      );
    }
    return files;
  }

  String _decodeComponent(String value) {
    try {
      return Uri.decodeComponent(value);
    } catch (_) {
      return value;
    }
  }

  DateTime? _parseDate(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      return HttpDate.parse(raw);
    } catch (_) {
      return DateTime.tryParse(raw);
    }
  }

  String _unescapeXml(String value) => value
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");
}
