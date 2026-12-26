/// Consistent UTC timestamp formatting for cached data, summaries and guides.
abstract final class UtcTimeFormat {
  static String format(DateTime value) {
    final utc = value.toUtc();
    final two = (int n) => n.toString().padLeft(2, '0');
    return '${utc.year}-${two(utc.month)}-${two(utc.day)} '
        '${two(utc.hour)}:${two(utc.minute)}';
  }

  static String label(DateTime cachedAt) =>
      'Cached · last updated ${format(cachedAt)} UTC';
}
