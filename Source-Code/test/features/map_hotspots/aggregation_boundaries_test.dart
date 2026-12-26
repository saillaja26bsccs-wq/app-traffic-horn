import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/noise_thresholds.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/utils/geo_cell_utils.dart';
import 'package:honkless/features/map_hotspots/domain/models/aggregated_insight.dart';
import 'package:honkless/features/map_hotspots/domain/models/hotspot_confidence.dart';
import 'package:honkless/features/map_hotspots/domain/models/noise_hotspot.dart';
import 'package:honkless/features/map_hotspots/domain/models/time_window.dart';
import 'package:honkless/features/map_hotspots/domain/services/aggregated_insights_service.dart';
import 'package:honkless/features/map_hotspots/domain/services/hotspot_aggregator.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';

final _reference = DateTime.utc(2026, 1, 2, 12, 0);
final _cutoff = DateTime.utc(2026, 1, 1, 12, 0);

NoiseSession _session({
  required String id,
  required DateTime startedAt,
  int samples = 10,
  double averageDb = 70,
  String? areaCellId = '28.60_77.20',
  bool isValid = true,
  RecordOrigin origin = RecordOrigin.userGenerated,
}) =>
    NoiseSession(
      id: id,
      startedAt: startedAt,
      endedAt: startedAt.add(const Duration(minutes: 10)),
      averageDb: averageDb,
      peakDb: averageDb + 10,
      hornCount: 0,
      sampleCount: samples,
      areaCellId: areaCellId,
      isValid: isValid,
      origin: origin,
    );

/// Three distinct sessions with [samplesPerSession] numeric estimates each,
/// near [_reference] inside the same 6-hour bucket.
List<NoiseSession> _trio({
  int samplesPerSession = 7,
  double averageDb = 70,
  DateTime? startedAt,
  String areaCellId = '28.60_77.20',
}) =>
    [
      _session(
        id: 'a',
        startedAt: startedAt ?? _reference.subtract(const Duration(minutes: 20)),
        samples: samplesPerSession,
        averageDb: averageDb,
        areaCellId: areaCellId,
      ),
      _session(
        id: 'b',
        startedAt: startedAt ?? _reference.subtract(const Duration(minutes: 15)),
        samples: samplesPerSession,
        averageDb: averageDb,
        areaCellId: areaCellId,
      ),
      _session(
        id: 'c',
        startedAt: startedAt ?? _reference.subtract(const Duration(minutes: 10)),
        samples: samplesPerSession,
        averageDb: averageDb,
        areaCellId: areaCellId,
      ),
    ];

NoiseHotspot _hotspot({
  String cellId = '28.60_77.20',
  double averageDb = 70,
  int sampleCount = 30,
  int sessionCount = 4,
  DateTime? windowStart,
}) {
  final center = GeoCellUtils.centerForCellId(cellId)!;
  final start = windowStart ?? DateTime.utc(2026, 12, 23, 6);
  return NoiseHotspot(
    areaCellId: cellId,
    latitude: center.lat,
    longitude: center.lng,
    averageDb: averageDb,
    sampleCount: sampleCount,
    sessionCount: sessionCount,
    hornEvents: 0,
    window: TimeWindow.last24Hours,
    windowStart: start,
    windowEnd: start.add(const Duration(hours: 6)),
    updatedAt: DateTime.utc(2026, 12, 23, 12),
  );
}

void main() {
  const aggregator = HotspotAggregator();
  const insightsService = AggregatedInsightsService();

  group('HotspotAggregator — publication boundaries', () {
    test('publishes at exactly 20 samples and 3 distinct sessions', () {
      final exact = aggregator.aggregate(
        _trio(samplesPerSession: 7),
        window: TimeWindow.last24Hours,
        now: _reference,
      );
      expect(exact, hasLength(1));
      expect(exact.single.sampleCount, RewardConstants.minSamplesForHotspot);
      expect(exact.single.sessionCount, RewardConstants.minSessionsForHotspot);
      expect(exact.single.confidence, HotspotConfidence.moderate);
      expect(exact.single.hasSufficientData, isTrue);

      final belowSamples = aggregator.aggregate(
        _trio(samplesPerSession: 6),
        window: TimeWindow.last24Hours,
        now: _reference,
      );
      expect(belowSamples, isEmpty);

      final belowSessions = aggregator.aggregate(
        _trio().take(2),
        window: TimeWindow.last24Hours,
        now: _reference,
      );
      expect(belowSessions, isEmpty);
    });

    test('duplicate session IDs never count as distinct sessions', () {
      final duplicated = [
        _session(
          id: 'same-id',
          startedAt: _reference.subtract(const Duration(minutes: 20)),
          samples: 10,
        ),
        _session(
          id: 'same-id',
          startedAt: _reference.subtract(const Duration(minutes: 15)),
          samples: 10,
        ),
        _session(
          id: 'same-id',
          startedAt: _reference.subtract(const Duration(minutes: 10)),
          samples: 10,
        ),
      ];
      final result = aggregator.aggregate(
        duplicated,
        window: TimeWindow.last24Hours,
        now: _reference,
      );
      expect(result, isEmpty);
    });

    test('rejects demo/sample, invalid, fine-cell and untagged rows', () {
      final excluded = <NoiseSession>[
        ..._trio().map((s) => s.copyWith(origin: RecordOrigin.demo)),
        ..._trio().map((s) => s.copyWith(origin: RecordOrigin.sample)),
        ..._trio().map((s) => s.copyWith(isValid: false)),
        ..._trio().map((s) => s.copyWith(areaCellId: '28.6139_77.2090')),
        ..._trio().map((s) => s.copyWith(clearAreaCell: true)),
      ];
      expect(
        aggregator.aggregate(
          excluded,
          window: TimeWindow.last24Hours,
          now: _reference,
        ),
        isEmpty,
      );
    });
  });

  group('HotspotAggregator — area/time bucket boundaries', () {
    test('respects exact 24-hour cutoff and excludes future sessions', () {
      final atCutoff = aggregator.aggregate(
        _trio(startedAt: _cutoff),
        window: TimeWindow.last24Hours,
        now: _reference,
      );
      expect(atCutoff, hasLength(1));
      expect(atCutoff.single.windowStart, _cutoff);

      final justBeforeCutoff = aggregator.aggregate(
        _trio(startedAt: _cutoff.subtract(const Duration(milliseconds: 1))),
        window: TimeWindow.last24Hours,
        now: _reference,
      );
      expect(justBeforeCutoff, isEmpty);

      final justAfterReference = aggregator.aggregate(
        _trio(startedAt: _reference.add(const Duration(milliseconds: 1))),
        window: TimeWindow.last24Hours,
        now: _reference,
      );
      expect(justAfterReference, isEmpty);
    });

    test('sessions at the exact reference time fold into the preceding bucket',
        () {
      final result = aggregator.aggregate(
        _trio(startedAt: _reference),
        window: TimeWindow.last24Hours,
        now: _reference,
      );
      expect(result, hasLength(1));
      expect(result.single.windowStart, _reference.subtract(const Duration(hours: 6)));
      expect(result.single.windowEnd, _reference);
    });

    test('exact UTC midnight folds into the preceding 6-hour bucket', () {
      final midnight = DateTime.utc(2026, 1, 2, 0, 0);
      final result = aggregator.aggregate(
        [
          _session(id: 'a', startedAt: midnight.subtract(const Duration(minutes: 20)), samples: 10),
          _session(id: 'b', startedAt: midnight.subtract(const Duration(minutes: 10)), samples: 5),
          _session(id: 'c', startedAt: midnight.subtract(const Duration(minutes: 1)), samples: 5),
        ],
        window: TimeWindow.last24Hours,
        now: midnight,
      );
      expect(result, hasLength(1));
      expect(result.single.windowStart, DateTime.utc(2026, 1, 1, 18));
      expect(result.single.windowEnd, midnight);
    });

    test('7-day view enforces the 7-day cutoff and 1-day UTC buckets', () {
      final start = DateTime.utc(2025, 12, 28, 9, 0);
      final exactCutoff = _reference.subtract(const Duration(days: 7));
      final atCutoff = aggregator.aggregate(
        _trio(startedAt: exactCutoff),
        window: TimeWindow.last7Days,
        now: _reference,
      );
      expect(atCutoff, hasLength(1));
      expect(atCutoff.single.windowStart, exactCutoff);
      expect(atCutoff.single.windowEnd, DateTime.utc(2025, 12, 28, 0).add(const Duration(days: 1)));

      expect(
        aggregator.aggregate(
          _trio(startedAt: exactCutoff.subtract(const Duration(milliseconds: 1))),
          window: TimeWindow.last7Days,
          now: _reference,
        ),
        isEmpty,
      );
      expect(start.isBefore(exactCutoff), isFalse);
    });

    test('sorts by descending average then cell ID then window start', () {
      final result = aggregator.aggregate(
        [
          ..._trio(averageDb: 60, areaCellId: '28.62_77.22'),
          ..._trio(averageDb: 80, areaCellId: '28.62_77.22'),
          ..._trio(averageDb: 80, areaCellId: '28.60_77.20'),
        ],
        window: TimeWindow.last24Hours,
        now: _reference,
      );
      expect(
        result.map((h) => h.areaCellId).toList(),
        ['28.60_77.20', '28.62_77.22'],
      );
      expect(result.first.averageDb, 80);
    });

    test('opt-in sharing returns the same aggregate-only payload', () {
      final input = _trio();
      expect(
        aggregator.buildShareableAggregates(
          input,
          aggregationOptIn: false,
          window: TimeWindow.last24Hours,
          now: _reference,
        ),
        isEmpty,
      );
      final shared = aggregator.buildShareableAggregates(
        input,
        aggregationOptIn: true,
        window: TimeWindow.last24Hours,
        now: _reference,
      );
      expect(shared, hasLength(1));
      expect(shared.single.toMap().keys, isNot(contains('id')));
      expect(shared.single.toMap().keys, isNot(contains('sessionIds')));
    });
  });

  group('AggregatedInsightsService — trend and input boundaries', () {
    test('trend threshold is inclusive at ±3.0 dB rel.', () {
      final rising = insightsService.build(
        [
          _hotspot(averageDb: 60, windowStart: DateTime.utc(2026, 12, 23, 0)),
          _hotspot(averageDb: 63, windowStart: DateTime.utc(2026, 12, 23, 6)),
        ],
        window: TimeWindow.last24Hours,
      );
      expect(rising.areas.single.trend, InsightTrend.rising);

      final steady = insightsService.build(
        [
          _hotspot(averageDb: 60, windowStart: DateTime.utc(2026, 12, 23, 0)),
          _hotspot(averageDb: 62.9, windowStart: DateTime.utc(2026, 12, 23, 6)),
        ],
        window: TimeWindow.last24Hours,
      );
      expect(steady.areas.single.trend, InsightTrend.steady);

      final falling = insightsService.build(
        [
          _hotspot(averageDb: 63, windowStart: DateTime.utc(2026, 12, 23, 0)),
          _hotspot(averageDb: 60, windowStart: DateTime.utc(2026, 12, 23, 6)),
        ],
        window: TimeWindow.last24Hours,
      );
      expect(falling.areas.single.trend, InsightTrend.falling);
    });

    test('empty input and non-coarse inputs yield safe empty aggregates', () {
      final empty = insightsService.build(
        const <NoiseHotspot>[],
        window: TimeWindow.last7Days,
      );
      expect(empty.buckets, isEmpty);
      expect(empty.areas, isEmpty);
      expect(empty.totalSamples, 0);
      expect(empty.overallAverageDb, 0);
      expect(empty.isDemonstration, isFalse);

      final fineOnly = insightsService.build(
        [
          NoiseHotspot(
            areaCellId: '28.6139_77.2090',
            latitude: 28.6139,
            longitude: 77.2090,
            averageDb: 70,
            sampleCount: 30,
            sessionCount: 4,
            hornEvents: 0,
            windowStart: DateTime.utc(2026, 12, 23, 0),
            windowEnd: DateTime.utc(2026, 12, 23, 6),
            updatedAt: DateTime.utc(2026, 12, 23, 12),
          ),
        ],
        window: TimeWindow.last24Hours,
      );
      expect(fineOnly.buckets, isEmpty);
    });

    test('filter minSamples boundary keeps only qualifying buckets', () {
      final insights = insightsService.build(
        [
          _hotspot(sampleCount: 19, sessionCount: 3),
          _hotspot(sampleCount: 20, sessionCount: 3,
              windowStart: DateTime.utc(2026, 12, 23, 12)),
        ],
        window: TimeWindow.last24Hours,
      );
      final filtered = insights.filter(
        minSamples: RewardConstants.minSamplesForHotspot,
      );
      expect(filtered.buckets, hasLength(1));
      expect(filtered.buckets.single.sampleCount, 20);
    });
  });
}
