/// Файл (или папка) в удалённой директории WebDAV.
///
/// Используется для отображения списка резервных копий на сервере.
class WebDavFileInfo {
  const WebDavFileInfo({
    required this.name,
    required this.href,
    this.size,
    this.lastModified,
    this.isDirectory = false,
  });

  /// Имя файла без пути.
  final String name;

  /// Полная ссылка (href) из ответа WebDAV.
  final String href;

  /// Размер файла в байтах (если сервер его вернул).
  final int? size;

  /// Дата последнего изменения (если сервер её вернул).
  final DateTime? lastModified;

  /// Является ли ресурс папкой (collection).
  final bool isDirectory;

  /// Является ли файл резервной копией StorCard.
  bool get isBackupFile => name.toLowerCase().endsWith('.storcard');

  @override
  String toString() =>
      'WebDavFileInfo(name: $name, size: $size, '
      'lastModified: $lastModified, isDirectory: $isDirectory)';
}
