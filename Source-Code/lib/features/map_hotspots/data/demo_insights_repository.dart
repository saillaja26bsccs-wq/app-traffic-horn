import '../../../core/models/record_origin.dart';
import '../../../core/utils/geo_cell_utils.dart';
import '../domain/models/noise_hotspot.dart';
import '../domain/models/time_window.dart';
import '../domain/repositories/hotspot_repository.dart';

/// Clearly marked illustrative multi-period hotspot aggregates for previewing
/// the aggregated insights view (rising, falling and steady broad-area trends).
///
/// These records are **not** derived from the user's measurements, are not real
/// city noise statistics, and never contribute to real hotspots or rewards.
/// Every record carries [RecordOrigin.demo].
class DemoInsightsRepository implements HotspotRepository {
  const DemoInsightsRepository({DateTime Function()? clock}) : _clock = clock;

  final DateTime Function()? _clock;

  static const List<_DemoArea> _areas = <_DemoArea>[
    _DemoArea(
      cellId: '28.61_77.21',
      buckets: <_DemoBucket>[
        _DemoBucket(
          bucketsAgo: 3,
          averageDb: 66.0,
          sampleCount: 24,
          sessionCount: 3,
          hornEvents: 1,
        ),
        _DemoBucket(
          bucketsAgo: 2,
          averageDb: 68.4,
          sampleCount: 32,
          sessionCount: 4,
          hornEvents: 2,
        ),
        _DemoBucket(
          bucketsAgo: 1,
          averageDb: 70.1,
          sampleCount: 44,
          sessionCount: 5,
          hornEvents: 3,
        ),
        _DemoBucket(
          bucketsAgo: 0,
          averageDb: 78.4,
          sampleCount: 64,
          sessionCount: 7,
          hornEvents: 9,
        ),
      ],
    ),
    _DemoArea(
      cellId: '28.62_77.20',
      buckets: <_DemoBucket>[
        _DemoBucket(
          bucketsAgo: 2,
          averageDb: 77.0,
          sampleCount: 48,
          sessionCount: 5,
          hornEvents: 6,
        ),
        _DemoBucket(
          bucketsAgo: 1,
          averageDb: 74.6,
          sampleCount: 42,
          sessionCount: 5,
          hornEvents: 5,
        ),
        _DemoBucket(
          bucketsAgo: 0,
          averageDb: 71.2,
          sampleCount: 36,
          sessionCount: 4,
          hornEvents: 4,
        ),
      ],
    ),
    _DemoArea(
      cellId: '28.60_77.22',
      buckets: <_DemoBucket>[
        _DemoBucket(
          bucketsAgo: 1,
          averageDb: 63.0,
          sampleCount: 26,
          sessionCount: 3,
          hornEvents: 1,
        ),
        _DemoBucket(
          bucketsAgo: 0,
          averageDb: 63.5,
          sampleCount: 24,
          sessionCount: 3,
          hornEvents: 1,
        ),
      ],
    ),
  ];

  @override
  Future<List<NoiseHotspot>> getHotspots(TimeWindow window) async {
    final now = (_clock?.call() ?? DateTime.now()).toUtc();
    final dayStart = DateTime.utc(now.year, now.month, now.day);
    final currentStart = window == TimeWindow.last7Days
        ? dayStart
        : dayStart.add(
            Duration(hours: (now.difference(dayStart).inHours ~/ 6) * 6),
          );
    final cutoff = now.subtract(window.lookback);

    final hotspots = <NoiseHotspot>[];
    for (final area in _areas) {
      final center = GeoCellUtils.centerForCellId(area.cellId)!;
      for (final bucket in area.buckets) {
        final start = window == TimeWindow.last7Days
            ? currentStart.subtract(Duration(days: bucket.bucketsAgo))
            : currentStart.subtract(
                Duration(hours: 6 * bucket.bucketsAgo),
              );
        if (start.isBefore(cutoff)) continue;
        final bucketEnd = start.add(window.bucketDuration);
        final end = bucketEnd.isAfter(now) ? now : bucketEnd;
        if (!end.isAfter(start)) continue;
        hotspots.add(
          NoiseHotspot(
            areaCellId: area.cellId,
            latitude: center.lat,
            longitude: center.lng,
            averageDb: bucket.averageDb,
            sampleCount: bucket.sampleCount,
            sessionCount: bucket.sessionCount,
            hornEvents: bucket.hornEvents,
            window: window,
            windowStart: start,
            windowEnd: end,
            updatedAt: now,
            origin: RecordOrigin.demo,
          ),
        );
      }
    }
    return hotspots;
  }
}

class _DemoArea {
  const _DemoArea({
    required this.cellId,
    required this.buckets,
  });

  final String cellId;
  final List<_DemoBucket> buckets;
}

class _DemoBucket {
  const _DemoBucket({
    required this.bucketsAgo,
    required this.averageDb,
    required this.sampleCount,
    required this.sessionCount,
    required this.hornEvents,
  });

  /// Number of coarse buckets before the current bucket.
  final int bucketsAgo;
  final double averageDb;
  final int sampleCount;
  final int sessionCount;
  final int hornEvents;
}
