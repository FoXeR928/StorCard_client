/// Общие хелперы форматирования даты/времени.
///
/// Единый источник форматов вместо дублирования в UI-виджетах.
/// Все значения приводятся к локальному времени через [DateTime.toLocal].
library;

String _two(int value) => value.toString().padLeft(2, '0');

/// Время в формате `HH:MM` (локальное).
String formatTimeHm(DateTime value) {
  final local = value.toLocal();
  return '${_two(local.hour)}:${_two(local.minute)}';
}

/// Дата и время в формате `DD.MM.YYYY HH:MM` (локальное).
String formatDateTimeDdMmYyyyHm(DateTime value) {
  final local = value.toLocal();
  return '${_two(local.day)}.${_two(local.month)}.${local.year} '
      '${_two(local.hour)}:${_two(local.minute)}';
}

/// «сегодня в HH:MM» либо `DD.MM.YYYY в HH:MM` для более старых дат.
String formatBackupMoment(DateTime value) {
  final local = value.toLocal();
  final now = DateTime.now();
  final time = '${_two(local.hour)}:${_two(local.minute)}';
  final isToday =
      local.year == now.year && local.month == now.month && local.day == now.day;
  if (isToday) return 'сегодня в $time';
  return '${_two(local.day)}.${_two(local.month)}.${local.year} в $time';
}
