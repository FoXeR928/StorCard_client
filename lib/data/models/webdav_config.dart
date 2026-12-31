/// Конфигурация подключения к WebDAV для резервного копирования.
///
/// Хранится в защищённом хранилище (`SecureStorageService`), так как
/// содержит логин и пароль.
class WebDavConfig {
  const WebDavConfig({
    required this.serverUrl,
    required this.username,
    required this.password,
    this.remotePath = defaultRemotePath,
    this.lastBackupAt,
    this.autoBackupEnabled = false,
  });

  /// Целевая папка по умолчанию. Приложение не создаёт её автоматически.
  static const String defaultRemotePath = 'Backup/Storcard';

  final String serverUrl;
  final String username;
  final String password;
  final String remotePath;
  final DateTime? lastBackupAt;
  final bool autoBackupEnabled;

  /// URL без хвостовых слэшей.
  String get normalizedServerUrl =>
      serverUrl.trim().replaceAll(RegExp(r'/+$'), '');

  /// Путь к папке без ведущих/хвостовых слэшей и дублей.
  /// Если путь пустой — возвращается папка по умолчанию.
  String get normalizedRemotePath {
    var path = remotePath.trim().replaceAll('\\', '/');
    path = path.replaceAll(RegExp(r'/+'), '/');
    path = path.replaceAll(RegExp(r'^/|/$'), '');
    return path.isEmpty ? defaultRemotePath : path;
  }

  bool get hasValidServerUrl {
    final uri = Uri.tryParse(normalizedServerUrl);
    return uri != null &&
        (uri.isScheme('http') || uri.isScheme('https')) &&
        uri.host.isNotEmpty;
  }

  /// Заданы ли минимально необходимые параметры подключения.
  bool get isConfigured =>
      hasValidServerUrl &&
      username.trim().isNotEmpty &&
      password.isNotEmpty;

  WebDavConfig copyWith({
    String? serverUrl,
    String? username,
    String? password,
    String? remotePath,
    DateTime? lastBackupAt,
    bool clearLastBackupAt = false,
    bool? autoBackupEnabled,
  }) {
    return WebDavConfig(
      serverUrl: serverUrl ?? this.serverUrl,
      username: username ?? this.username,
      password: password ?? this.password,
      remotePath: remotePath ?? this.remotePath,
      lastBackupAt: clearLastBackupAt
          ? null
          : (lastBackupAt ?? this.lastBackupAt),
      autoBackupEnabled: autoBackupEnabled ?? this.autoBackupEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
    'serverUrl': serverUrl,
    'username': username,
    'password': password,
    'remotePath': remotePath,
    'lastBackupAt': lastBackupAt?.toIso8601String(),
    'autoBackupEnabled': autoBackupEnabled,
  };

  factory WebDavConfig.fromJson(Map<String, dynamic> json) {
    final rawPath = _string(json['remotePath'] ?? json['remote_path']).trim();
    final rawLast = json['lastBackupAt'] ?? json['last_backup_at'];

    return WebDavConfig(
      serverUrl: _string(json['serverUrl'] ?? json['server_url']),
      username: _string(json['username']),
      password: _string(json['password']),
      remotePath: rawPath.isEmpty ? defaultRemotePath : rawPath,
      lastBackupAt: rawLast is String ? DateTime.tryParse(rawLast) : null,
      autoBackupEnabled:
          json['autoBackupEnabled'] == true ||
          json['auto_backup_enabled'] == true,
    );
  }

  static String _string(dynamic v) => v == null ? '' : v.toString();

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WebDavConfig &&
          serverUrl == other.serverUrl &&
          username == other.username &&
          password == other.password &&
          remotePath == other.remotePath &&
          lastBackupAt == other.lastBackupAt &&
          autoBackupEnabled == other.autoBackupEnabled;

  @override
  int get hashCode => Object.hash(
    serverUrl,
    username,
    password,
    remotePath,
    lastBackupAt,
    autoBackupEnabled,
  );

  @override
  String toString() =>
      'WebDavConfig(serverUrl: $serverUrl, username: $username, '
      'remotePath: $remotePath, lastBackupAt: $lastBackupAt, '
      'autoBackupEnabled: $autoBackupEnabled)';
}
