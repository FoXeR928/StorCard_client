/// Итог восстановления карт из резервного снапшота.
class BackupImportResult {
  const BackupImportResult({
    required this.inserted,
    required this.updated,
    required this.skipped,
  });

  const BackupImportResult.empty()
    : inserted = 0,
      updated = 0,
      skipped = 0;

  /// Добавлено новых карт.
  final int inserted;

  /// Обновлено существующих карт (по совпадению штрихкода).
  final int updated;

  /// Пропущено: пустые записи или карты с локальными несохранёнными правками.
  final int skipped;

  int get total => inserted + updated;
  bool get hasChanges => total > 0;
}
