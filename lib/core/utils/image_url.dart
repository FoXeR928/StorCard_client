/// Собирает абсолютный URL картинки карты.
///
/// Если [raw] уже абсолютный (`http…`) — возвращается как есть. Иначе он
/// считается относительным путём и склеивается с [serverUrl] (с учётом
/// лишних слэшей). Единый источник вместо дублирования в `CardImage` и
/// `FullscreenImage`.
String resolveImageUrl(String raw, String? serverUrl) {
  if (raw.startsWith('http')) return raw;

  final base = serverUrl ?? '';
  final cleanBase = base.endsWith('/')
      ? base.substring(0, base.length - 1)
      : base;
  final cleanRaw = raw.startsWith('/') ? raw.substring(1) : raw;
  return '$cleanBase/$cleanRaw';
}
