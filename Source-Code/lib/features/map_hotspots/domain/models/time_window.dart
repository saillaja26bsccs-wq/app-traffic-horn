/// Coarse aggregation time ranges. Each range is divided into broad buckets so
/// reports never reveal when an individual user travelled through an area.
enum TimeWindow {
  last24Hours,
  last7Days;

  String get label => switch (this) {
        TimeWindow.last24Hours => '24 hours',
        TimeWindow.last7Days => '7 days',
      };

  Duration get lookback => switch (this) {
        TimeWindow.last24Hours => const Duration(hours: 24),
        TimeWindow.last7Days => const Duration(days: 7),
      };

  /// Broad bucket size: 6 hours for the 24-hour view, 1 day for the 7-day view.
  Duration get bucketDuration => switch (this) {
        TimeWindow.last24Hours => const Duration(hours: 6),
        TimeWindow.last7Days => const Duration(days: 1),
      };
}
