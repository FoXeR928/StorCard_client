import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:storcard_client/data/local/app_database.dart';
import 'package:storcard_client/data/local/database_service.dart';
import 'package:storcard_client/data/models/backup_card_dto.dart';
import 'package:storcard_client/data/services/card_repository.dart';

void main() {
  late AppDatabase db;
  late CardRepository repo;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    DatabaseService.instance.overrideForTest(db);
    repo = CardRepository(DatabaseService.instance);
  });

  tearDown(() async {
    await db.close();
  });

  test('toggleFavorite меняет статус избранного в БД', () async {
    // 1. Создаем карту
    final id = await repo.createCard(
      name: 'Тест',
      barcode: '123',
      codeType: 'code128',
      ownerLogin: 'user1',
    );

    // 2. Проверяем, что по умолчанию не избранная
    var card = await repo.getById(id);
    expect(card!.isFavorite, false);

    // 3. Дергаем избранное
    await repo.toggleFavorite(id, true);
    card = await repo.getById(id);
    expect(card!.isFavorite, true);

    // 4. Убираем из избранного
    await repo.toggleFavorite(id, false);
    card = await repo.getById(id);
    expect(card!.isFavorite, false);
  });

  test('importCardsFromBackup вставляет новые карты без конфликтов ID', () async {
    const backup = [
      BackupCardDto(
        name: 'A',
        barcode: '111',
        codeType: 'ean13',
        isFavorite: true,
      ),
      BackupCardDto(name: 'B', barcode: '222'),
    ];

    final result = await repo.importCardsFromBackup(
      backup,
      ownerLogin: 'user1',
    );

    expect(result.inserted, 2);
    expect(result.updated, 0);
    expect(result.skipped, 0);

    final cards = await db.select(db.cardsTable).get();
    expect(cards.length, 2);

    final a = cards.firstWhere((c) => c.barcode == '111');
    expect(a.name, 'A');
    expect(a.codeType, 'ean13');
    expect(a.isFavorite, true);
    expect(a.ownerLogin, 'user1');
    expect(a.isDirty, true);
    expect(a.pendingDelete, false);

    final b = cards.firstWhere((c) => c.barcode == '222');
    expect(b.name, 'B');
    expect(b.isFavorite, false);
  });

  test(
    'importCardsFromBackup дедуплицирует по barcode и сохраняет локальный ID',
    () async {
      final first = await repo.importCardsFromBackup(
        const [BackupCardDto(name: 'Old', barcode: '111', about: 'old')],
        ownerLogin: 'user1',
      );
      expect(first.inserted, 1);

      final created = (await db.select(db.cardsTable).get()).single;
      // Имитируем успешную синхронизацию: карта стала "чистой"
      await (db.update(db.cardsTable)..where((t) => t.id.equals(created.id)))
          .write(const CardsTableCompanion(isDirty: Value(false)));

      final second = await repo.importCardsFromBackup(
        const [
          BackupCardDto(
            name: 'New',
            barcode: '111',
            about: 'new',
            isFavorite: true,
          ),
        ],
        ownerLogin: 'user1',
      );

      expect(second.inserted, 0);
      expect(second.updated, 1);
      expect(second.skipped, 0);

      final cards = await db.select(db.cardsTable).get();
      expect(cards.length, 1);
      expect(cards.single.id, created.id);
      expect(cards.single.name, 'New');
      expect(cards.single.about, 'new');
      expect(cards.single.isFavorite, true);
      expect(cards.single.isDirty, true);
    },
  );

  test(
    'importCardsFromBackup не затирает локальные несинхронизированные карты',
    () async {
      await repo.createCard(
        name: 'Локальная правка',
        barcode: '111',
        codeType: 'code128',
        ownerLogin: 'user1',
      ); // isDirty = true

      final result = await repo.importCardsFromBackup(
        const [BackupCardDto(name: 'Из бэкапа', barcode: '111')],
        ownerLogin: 'user1',
      );

      expect(result.inserted, 0);
      expect(result.updated, 0);
      expect(result.skipped, 1);

      final cards = await db.select(db.cardsTable).get();
      expect(cards.length, 1);
      expect(cards.single.name, 'Локальная правка');
    },
  );

  test('importCardsFromBackup восстанавливает карту с pendingDelete', () async {
    final id = await repo.createCard(
      name: 'Удалённая',
      barcode: '333',
      codeType: 'code128',
      ownerLogin: 'user1',
    );
    await repo.softDeleteCard(id); // pendingDelete = true, isDirty = true

    final result = await repo.importCardsFromBackup(
      const [BackupCardDto(name: 'Восстановленная', barcode: '333')],
      ownerLogin: 'user1',
    );

    expect(result.inserted, 0);
    expect(result.updated, 1);
    expect(result.skipped, 0);

    final card = await repo.getById(id);
    expect(card, isNotNull);
    expect(card!.pendingDelete, false);
    expect(card.name, 'Восстановленная');
    expect(card.isDirty, true);
  });

  test('importCardsFromBackup пропускает пустые записи', () async {
    final result = await repo.importCardsFromBackup(
      const [BackupCardDto(name: ' ', barcode: '')],
      ownerLogin: 'user1',
    );
    expect(result.inserted, 0);
    expect(result.updated, 0);
    expect(result.skipped, 1);
    expect(await db.select(db.cardsTable).get(), isEmpty);
  });
}
