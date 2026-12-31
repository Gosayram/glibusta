String formatBytes(int bytes) {
  if (bytes < 1024) return '$bytes Б';
  final (value, unit) = switch (bytes) {
    < 1024 * 1024 => ((bytes / 1024).toStringAsFixed(1), 'КБ'),
    < 1024 * 1024 * 1024 => ((bytes / (1024 * 1024)).toStringAsFixed(1), 'МБ'),
    _ => ((bytes / (1024 * 1024 * 1024)).toStringAsFixed(2), 'ГБ'),
  };
  return '${value.replaceFirst('.', ',')} $unit';
}

/// The form of a Russian noun after [count]: 1 книга, 2 книги, 5 книг, 21 книга.
String pluralRu(int count, String one, String few, String many) {
  final tens = count % 100;
  final units = count % 10;
  if (tens >= 11 && tens <= 14) return many;
  if (units == 1) return one;
  return units >= 2 && units <= 4 ? few : many;
}
