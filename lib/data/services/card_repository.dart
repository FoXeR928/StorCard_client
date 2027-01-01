import 'package:drift/drift.dart';

import '../local/app_database.dart';
import '../local/database_service.dart';
import '../models/backup_card_dto.dart';
import '../models/backup_import_result.dart';

class CardRepository {
  CardRepository(this._service);
  final DatabaseService _service;
  AppDatabase get _db => _service.db;

  /// Стрим карт, принадлежащих конкретному юзеру.
  /// Если ownerLogin == null, отдаёт локальные карты (офлайн-режим).
  Stream<List<Cards>> watchVisibleCards(String? ownerLogin) =>
      _visibleCardsQuery(ownerLogin).watch();

  /// Разовый снимок карт пользователя (без подписки на поток).
  /// Используется при формировании резервной копии.
  Future<List<Cards>> getVisibleCards(String? ownerLogin) =>
      _visibleCardsQuery(ownerLogin).get();

  /// Общий конструктор выборки видимых карт (не удалённых, по владельцу),
  /// отсортированных по имени. Единый источник для [watchVisibleCards]
  /// и [getVisibleCards].
  SimpleSelectStatement<$CardsTableTable, Cards> _visibleCardsQuery(
    String? ownerLogin,
  ) {
    final q = _db.select(_db.cardsTable)
      ..where((t) => t.pendingDelete.equals(false));

    if (ownerLogin == null) {
      q.where((t) => t.ownerLogin.isNull());
    } else {
      q.where((t) => t.ownerLogin.equals(ownerLogin));
    }
    q.orderBy([(t) => OrderingTerm.asc(t.name)]);
    return q;
  }

  /// Разовый снимок «собственных» карт для выгрузки (WebDAV-бэкап и локальный
  /// экспорт в файл).
  ///
  /// В отличие от [getVisibleCards] исключает расшаренные чужие карты: берутся
  /// только личные — локальные/offline (`serverOwnerLogin == null`) либо те,
  /// где владелец на сервере совпадает с текущим аккаунтом. Не удалённые
  /// (`pendingDelete == false`), отсортированы по имени.
  Future<List<Cards>> getOwnCardsForBackup(String? ownerLogin) {
    final q = _db.select(_db.cardsTable)
      ..where((t) => t.pendingDelete.equals(false));

    if (ownerLogin == null) {
      q.where((t) => t.ownerLogin.isNull());
    } else {
      q.where(
        (t) =>
            t.ownerLogin.equals(ownerLogin) &
            (t.serverOwnerLogin.isNull() |
                t.serverOwnerLogin.equals(ownerLogin)),
      );
    }
    q.orderBy([(t) => OrderingTerm.asc(t.name)]);
    return q.get();
  }

  Future<Cards?> getById(int id) => (_db.select(
    _db.cardsTable,
  )..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<int> createCard({
    required String name,
    required String barcode,
    required String codeType,
    required String? ownerLogin,
    String? about,
    String? image,
  }) {
    return _db
        .into(_db.cardsTable)
        .insert(
          CardsTableCompanion.insert(
            name: name,
            barcode: barcode,
            codeType: Value(codeType),
            about: Value(about),
            image: Value(image),
            ownerLogin: Value(ownerLogin),
            isDirty: const Value(true),
            pendingDelete: const Value(false),
          ),
        );
  }

  Future<void> updateCard(
    int id, {
    required String name,
    required String barcode,
    required String codeType,
    String? about,
    String? image,
  }) async {
    await (_db.update(_db.cardsTable)..where((t) => t.id.equals(id))).write(
      CardsTableCompanion(
        name: Value(name),
        barcode: Value(barcode),
        codeType: Value(codeType),
        about: Value(about),
        image: Value(image),
        isDirty: const Value(true), // Помечаем для синхронизации
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Мягкое удаление — карта исчезает из UI, но остается в БД с флагом pendingDelete.
  Future<void> softDeleteCard(int id) async {
    await (_db.update(_db.cardsTable)..where((t) => t.id.equals(id))).write(
      CardsTableCompanion(
        pendingDelete: const Value(true),
        isDirty: const Value(true),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }

  /// Считает карты, созданные до входа в аккаунт.
  Future<int> countLocalOnlyCards() async {
    final q = _db.selectOnly(_db.cardsTable)
      ..addColumns([_db.cardsTable.id.count()])
      ..where(
        _db.cardsTable.ownerLogin.isNull() &
            _db.cardsTable.pendingDelete.equals(false),
      );
    final row = await q.getSingle();
    return row.read(_db.cardsTable.id.count()) ?? 0;
  }

  /// Привязывает все офлайн-карты к текущему юзеру при входе.
  Future<int> assignLocalCardsTo(String ownerLogin) async {
    return (_db.update(_db.cardsTable)
          ..where((t) => t.ownerLogin.isNull() & t.pendingDelete.equals(false)))
        .write(
          CardsTableCompanion(
            ownerLogin: Value(ownerLogin),
            isDirty: const Value(true),
            updatedAt: Value(DateTime.now()),
          ),
        );
  }

  /// Импортирует карты из резервного снапшота с безопасным слиянием:
  /// - дедупликация по штрихкоду (внешние ID не используются);
  /// - карты с локальными несинхронизированными правками не затираются;
  /// - удалённые (`pendingDelete`) карты восстанавливаются.
  Future<BackupImportResult> importCardsFromBackup(
    List<BackupCardDto> cards, {
    String? ownerLogin,
  }) async {
    var inserted = 0;
    var updated = 0;
    var skipped = 0;

    for (final dto in cards) {
      if (!dto.isValid) {
        skipped++;
        continue;
      }

      final name = dto.name.trim().isEmpty ? 'Без названия' : dto.name.trim();
      final barcode = dto.barcode.trim();
      final codeType = dto.codeType.trim().isEmpty
          ? 'code128'
          : dto.codeType.trim();

      final existing = await _findCardForBackupImport(
        barcode: barcode,
        name: name,
        ownerLogin: ownerLogin,
      );

      if (existing == null) {
        await _db
            .into(_db.cardsTable)
            .insert(
              CardsTableCompanion.insert(
                name: name,
                barcode: barcode,
                about: Value(dto.about),
                image: Value(dto.image),
                codeType: Value(codeType),
                ownerLogin: Value(ownerLogin),
                isFavorite: Value(dto.isFavorite),
                isDirty: const Value(true),
                pendingDelete: const Value(false),
              ),
            );
        inserted++;
        continue;
      }

      // Не затираем карту, у которой есть несохранённые локальные правки.
      if (existing.isDirty && !existing.pendingDelete) {
        skipped++;
        continue;
      }

      await (_db.update(
        _db.cardsTable,
      )..where((t) => t.id.equals(existing.id))).write(
        CardsTableCompanion(
          name: Value(name),
          barcode: Value(barcode),
          about: Value(dto.about),
          image: dto.image == null
              ? const Value<String?>.absent()
              : Value(dto.image),
          codeType: Value(codeType),
          isFavorite: Value(dto.isFavorite || existing.isFavorite),
          isDirty: const Value(true),
          pendingDelete: const Value(false),
          updatedAt: Value(DateTime.now()),
        ),
      );
      updated++;
    }

    return BackupImportResult(
      inserted: inserted,
      updated: updated,
      skipped: skipped,
    );
  }

  Future<Cards?> _findCardForBackupImport({
    required String barcode,
    required String name,
    required String? ownerLogin,
  }) {
    final query = _db.select(_db.cardsTable);

    if (ownerLogin == null) {
      query.where((t) => t.ownerLogin.isNull());
    } else {
      query.where((t) => t.ownerLogin.equals(ownerLogin));
    }

    if (barcode.isNotEmpty) {
      query.where((t) => t.barcode.equals(barcode));
    } else {
      query.where((t) => t.barcode.equals('') & t.name.equals(name));
    }

    query.limit(1);
    return query.getSingleOrNull();
  }

  /// Переключает статус "Избранное".
  Future<void> toggleFavorite(int id, bool isFavorite) async {
    await (_db.update(_db.cardsTable)..where((t) => t.id.equals(id))).write(
      CardsTableCompanion(
        isFavorite: Value(isFavorite),
        updatedAt: Value(DateTime.now()),
      ),
    );
  }
}
