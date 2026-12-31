import 'package:flutter_test/flutter_test.dart';
import 'package:storcard_client/core/theme/app_palettes.dart';

void main() {
  test('byId возвращает палитру по id', () {
    expect(AppPalettes.byId('blue').label, 'Синий');
    expect(AppPalettes.byId(AppPalettes.defaultId).id, 'green');
  });

  test('byId возвращает fallback для неизвестного id', () {
    expect(AppPalettes.byId('unknown').id, AppPalettes.defaultId);
  });

  test('Список палитр не пуст, id уникальны и включают дефолтный', () {
    final ids = AppPalettes.all.map((p) => p.id).toList();
    expect(ids, isNotEmpty);
    expect(ids.toSet().length, ids.length);
    expect(ids, contains(AppPalettes.defaultId));
  });
}
