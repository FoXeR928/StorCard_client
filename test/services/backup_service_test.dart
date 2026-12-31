import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:storcard_client/data/local/app_database.dart';
import 'package:storcard_client/data/services/backup_service.dart';

void main() {
  final service = BackupService.instance;
  const testPassword = 'my_super_secret_pass';

  test('Шифрование и расшифровка проходят успешно', () {
    final data = {
      'version': 2,
      'cards': [
        {'name': 'Test', 'barcode': '123'},
      ],
    };
    final jsonString = jsonEncode(data);

    // Шифруем
    final encryptedBytes = service.encryptToBytes(jsonString, testPassword);
    expect(encryptedBytes.isNotEmpty, true);

    // Расшифровываем
    final decryptedString = service.decryptFromBytes(
      encryptedBytes,
      testPassword,
    );

    expect(decryptedString, isNotNull);
    expect(jsonDecode(decryptedString!), equals(data));
  });

  test('Расшифровка с неверным паролем возвращает null', () {
    final data = {'foo': 'bar'};
    final encryptedBytes = service.encryptToBytes(
      jsonEncode(data),
      testPassword,
    );

    // Пробуем неверный пароль
    final decryptedString = service.decryptFromBytes(
      encryptedBytes,
      'wrong_password',
    );

    expect(decryptedString, isNull);
  });

  test('Расшифровка поврежденного файла возвращает null', () {
    final badBytes = [1, 2, 3]; // Меньше 16 байт
    final decryptedString = service.decryptFromBytes(badBytes, testPassword);

    expect(decryptedString, isNull);
  });

  test('createBackupPayload / parseBackupPayload: полный цикл', () {
    final now = DateTime(2026, 12, 30, 12);
    final cards = [
      Cards(
        id: 1,
        serverId: 'srv-1',
        name: 'Пятёрочка',
        about: 'Скидка 5%',
        barcode: '1234567890',
        image: 'media/p.jpg',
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

    final bytes = service.createBackupPayload(
      cards: cards,
      password: testPassword,
    );
    expect(bytes.isNotEmpty, true);

    final parsed = service.parseBackupPayload(
      bytes: bytes,
      password: testPassword,
    );
    expect(parsed, isNotNull);
    expect(parsed!.length, 1);

    final card = parsed.single;
    expect(card.name, 'Пятёрочка');
    expect(card.barcode, '1234567890');
    expect(card.about, 'Скидка 5%');
    expect(card.codeType, 'ean13');
    expect(card.image, 'media/p.jpg');
    expect(card.isFavorite, true);
  });

  test('parseBackupPayload с неверным паролем возвращает null', () {
    final bytes = service.createBackupPayload(
      cards: const [],
      password: testPassword,
    );

    expect(
      service.parseBackupPayload(bytes: bytes, password: 'wrong_password'),
      isNull,
    );
  });

  test('parseBackupPayload поддерживает старый формат version 1', () {
    final legacy = {
      'version': 1,
      'cards': [
        {
          'name': 'Старая карта',
          'barcode': '111',
          'about': 'old',
          'codeType': 'code128',
        },
      ],
    };
    final bytes = service.encryptToBytes(jsonEncode(legacy), testPassword);

    final parsed = service.parseBackupPayload(
      bytes: bytes,
      password: testPassword,
    );

    expect(parsed, isNotNull);
    expect(parsed!.length, 1);
    expect(parsed.single.name, 'Старая карта');
    expect(parsed.single.barcode, '111');
    expect(parsed.single.isFavorite, false);
  });

  test('parseBackupPayload отбрасывает пустые записи и чужие форматы', () {
    final mixed = {
      'version': 2,
      'cards': [
        {'name': '', 'barcode': ''},
        {'name': 'OK', 'barcode': '222', 'is_favorite': true},
        'not a map',
      ],
    };
    final bytes = service.encryptToBytes(jsonEncode(mixed), testPassword);

    final parsed = service.parseBackupPayload(
      bytes: bytes,
      password: testPassword,
    );

    expect(parsed, isNotNull);
    expect(parsed!.length, 1);
    expect(parsed.single.name, 'OK');
    expect(parsed.single.isFavorite, true);

    final notCards = service.encryptToBytes(
      jsonEncode({'foo': 'bar'}),
      testPassword,
    );
    expect(
      service.parseBackupPayload(bytes: notCards, password: testPassword),
      isNull,
    );
  });
}
