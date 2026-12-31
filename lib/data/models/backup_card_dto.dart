/// Карта в зашифрованном резервном снапшоте.
///
/// Хранит только пользовательские данные карты — без локального `id`
/// и серверных идентификаторов, чтобы восстановление не создавало
/// конфликтов локальных ID.
class BackupCardDto {
  const BackupCardDto({
    required this.name,
    required this.barcode,
    this.about,
    this.codeType = 'code128',
    this.image,
    this.isFavorite = false,
  });

  final String name;
  final String barcode;
  final String? about;
  final String codeType;
  final String? image;
  final bool isFavorite;

  /// Запись пригодна для импорта, если есть хотя бы название или штрихкод.
  bool get isValid => name.trim().isNotEmpty || barcode.trim().isNotEmpty;

  factory BackupCardDto.fromJson(Map<String, dynamic> json) {
    return BackupCardDto(
      name: _string(json['name']),
      barcode: _string(json['barcode']),
      about: _nullableString(json['about']),
      codeType:
          _nullableString(json['codeType'] ?? json['code_type']) ?? 'code128',
      image: _nullableString(json['image']),
      isFavorite:
          json['isFavorite'] == true || json['is_favorite'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'barcode': barcode,
    'about': about,
    'codeType': codeType,
    'image': image,
    'isFavorite': isFavorite,
  };

  static String _string(dynamic v) => v == null ? '' : v.toString();

  static String? _nullableString(dynamic v) {
    if (v == null) return null;
    final s = v.toString();
    return s.isEmpty ? null : s;
  }
}
