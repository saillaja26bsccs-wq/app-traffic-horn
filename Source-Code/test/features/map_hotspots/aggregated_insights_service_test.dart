import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/noise_thresholds.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/utils/geo_cell_utils.dart';
import 'package:honkless/features/map_hotspots/data/demo_insights_repository.dart';
import 'package:honkless/features/map_hotspots/domain/models/aggregated_insight.dart';
import 'package:honkless/features/map_hotspots/domain/models/hotspot_confidence.dart';
import 'package:honkless/features/map_hotspots/domain/models/noise_hotspot.dart';
import 'package:honkless/features/map_hotspots/domain/models/time_window.dart';
import 'package:honkless/features/map_hotspots/domain/services/aggregated_insights_service.dart';
import 'package:honkless/features/monitoring/domain/models/noise_reading.dart';

final _now = DateTime.utc(2026, 12, 23, 10, 30);

NoiseHotspot _hotspot({
  String cellId = '28.61_77.21',
  double averageDb = 70,
  int sampleCount = 30,
  int sessionCount = 4,
  DateTime? windowStart,
  RecordOrigin origin = RecordOrigin.userGenerated,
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
    hornEvents: 2,
    window: TimeWindow.last24Hours,
    windowStart: start,
    windowEnd: start.add(const Duration(hours: 6)),
    updatedAt: _now,
    origin: origin,
  );
}

void main() {
  const service = AggregatedInsightsService();

  test('projects only coarse area cell IDs, coarse buckets and aggregate counts',
      () {
    final insights = service.build(
      [
        _hotspot(averageDb: 68, windowStart: DateTime.utc(2026, 12, 23, 0)),
        _hotspot(averageDb: 74, windowStart: DateTime.utc(2026, 12, 23, 6)),
      ],
      window: TimeWindow.last24Hours,
    );

    expect(insights.areas, hasLength(1));
    final area = insights.areas.single;
    expect(area.areaCellId, '28.61_77.21');
    expect(area.trend, InsightTrend.rising);
    expect(area.buckets, hasLength(2));
    expect(area.totalSamples, 60);
    expect(area.totalSessionContributions, 8);
    expect(area.averageDb, closeTo(71, 0.001));
    expect(area.latestConfidence, HotspotConfidence.moderate);
    expect(area.isIllustrative, isFalse);
    expect(insights.isDemonstration, isFalse);

    // Structural privacy check: no identifier-like fields exist on the model.
    final serialized = area.buckets.first.toString();
    expect(serialized, isNot(contains('sessionId')));
    expect(serialized, isNot(contains('userId')));
    expect(serialized, isNot(contains('deviceId')));
    expect(area.periodRangeLabel, contains('UTC'));
  });

  test('rejects non-coarse cell IDs and computes steady/falling/insufficient',
      () {
    final insights = service.build(
      [
        _hotspot(cellId: '28.61_77.21', averageDb: 70,
            windowStart: DateTime.utc(2026, 12, 22, 18)),
        _hotspot(cellId: '28.61_77.21', averageDb: 71,
            windowStart: DateTime.utc(2026, 12, 23, 0)),
        _hotspot(cellId: '28.62_77.20', averageDb: 80,
            windowStart: DateTime.utc(2026, 12, 22, 18)),
        _hotspot(cellId: '28.62_77.20', averageDb: 70,
            windowStart: DateTime.utc(2026, 12, 23, 0)),
        _hotspot(cellId: '28.60_77.22', averageDb: 85,
            windowStart: DateTime.utc(2026, 12, 23, 0)),
        _hotspot(cellId: '28.6139_77.2090', averageDb: 99),
      ],
      window: TimeWindow.last24Hours,
    );

    expect(insights.areaCellIds, ['28.60_77.22', '28.61_77.21', '28.62_77.20']);
    final byCell = {
      for (final area in insights.areas) area.areaCellId: area.trend,
    };
    expect(byCell['28.61_77.21'], InsightTrend.steady);
    expect(byCell['28.62_77.20'], InsightTrend.falling);
    expect(byCell['28.60_77.22'], InsightTrend.insufficient);
    expect(insights.buckets.length, 5);
  });

  test('withholds trend direction when endpoints lack evidence', () {
    final insights = service.build(
      [
        _hotspot(averageDb: 60, sampleCount: 1, sessionCount: 1,
            windowStart: DateTime.utc(2026, 12, 22, 18)),
        _hotspot(averageDb: 95, windowStart: DateTime.utc(2026, 12, 23, 0)),
      ],
      window: TimeWindow.last24Hours,
    );

    expect(insights.areas.single.trend, InsightTrend.insufficient);
    expect(insights.buckets.first.confidence, HotspotConfidence.low);
    expect(insights.buckets.first.hasSufficientData, isFalse);
    expect(
      insights.buckets.first.coverageSummary,
      contains('${RewardConstants.minSamplesForHotspot}'),
    );
  });

  test('filters by area, coverage, band and leaves bucket values unchanged', () {
    final insights = service.build(
      [
        _hotspot(cellId: '28.61_77.21', averageDb: 78,
            sampleCount: 120, sessionCount: 8,
            windowStart: DateTime.utc(2026, 12, 23, 0)),
        _hotspot(cellId: '28.62_77.20', averageDb: 60,
            sampleCount: 30, sessionCount: 4,
            windowStart: DateTime.utc(2026, 12, 23, 0)),
      ],
      window: TimeWindow.last24Hours,
    );

    final loudHigh = insights.filter(
      confidence: HotspotConfidence.high,
      band: NoiseBand.veryLoud,
    );
    expect(loudHigh.areas, hasLength(1));
    expect(loudHigh.areas.single.areaCellId, '28.61_77.21');
    expect(loudHigh.buckets.single.sampleCount, 120);
    expect(loudHigh.totalSamples, 120);

    final onlySecondArea = insights.filter(areaCellId: '28.62_77.20');
    expect(onlySecondArea.totalSamples, 30);
    expect(onlySecondArea.overallAverageDb, closeTo(60, 0.001));
  });

  test('demo insights repository supplies illustrative multi-period trends',
      () async {
    final repository = DemoInsightsRepository(clock: () => _now);
    final insights = service.build(
      await repository.getHotspots(TimeWindow.last24Hours),
      window: TimeWindow.last24Hours,
    );

    expect(insights.isDemonstration, isTrue);
    expect(insights.buckets.every((b) => b.origin == RecordOrigin.demo), isTrue);
    expect(insights.areas, hasLength(3));
    final byCell = {
      for (final area in insights.areas) area.areaCellId: area.trend,
    };
    expect(byCell['28.61_77.21'], InsightTrend.rising);
    expect(byCell['28.62_77.20'], InsightTrend.falling);
    expect(byCell['28.60_77.22'], InsightTrend.steady);
  });
}
