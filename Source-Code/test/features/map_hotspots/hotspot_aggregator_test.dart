import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/features/map_hotspots/domain/models/hotspot_confidence.dart';
import 'package:honkless/features/map_hotspots/domain/models/time_window.dart';
import 'package:honkless/features/map_hotspots/domain/services/hotspot_aggregator.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';

void main() {
  const aggregator = HotspotAggregator();
  // 2026-01-02 12:00 UTC: inside the 06:00–12:00 6-hour bucket for last24Hours
  // (cutoff 2026-01-01 12:00 -> buckets at 12:00, 18:00, 00:00, 06:00).
  final now = DateTime.utc(2026, 1, 2, 12, 0);

  NoiseSession session({
    required String id,
    required DateTime startedAt,
    required int samples,
    double averageDb = 70,
    String? areaCellId = '28.60_77.20',
  }) =>
      NoiseSession(
        id: id,
        startedAt: startedAt,
        endedAt: startedAt.add(const Duration(minutes: 10)),
        averageDb: averageDb,
        peakDb: 85,
        hornCount: 2,
        sampleCount: samples,
        areaCellId: areaCellId,
      );

  List<NoiseSession> threeInSameBucket({
    DateTime? at,
    double averageDb = 70,
    String? areaCellId = '28.60_77.20',
  }) =>
      [
        session(
          id: 's1',
          startedAt: at ?? now.subtract(const Duration(minutes: 20)),
          samples: 10,
          averageDb: averageDb - 10,
          areaCellId: areaCellId,
        ),
        session(
          id: 's2',
          startedAt: at ?? now.subtract(const Duration(minutes: 10)),
          samples: 5,
          averageDb: averageDb,
          areaCellId: areaCellId,
        ),
        session(
          id: 's3',
          startedAt: at ?? now,
          samples: 5,
          averageDb: averageDb + 10,
          areaCellId: areaCellId,
        ),
      ];

  test('excludes cells below the minimum sample threshold', () {
    final result = aggregator.aggregate(
      [
        session(id: 's1', startedAt: now, samples: 9),
        session(id: 's2', startedAt: now, samples: 9),
        session(id: 's3', startedAt: now, samples: 1),
      ],
      window: TimeWindow.last24Hours,
      now: now,
    );
    expect(result, isEmpty);
  });

  test('excludes a single session even with 20+ samples', () {
    final result = aggregator.aggregate(
      [session(id: 'solo', startedAt: now, samples: 60)],
      window: TimeWindow.last24Hours,
      now: now,
    );
    expect(result, isEmpty);
  });

  test('publishes broad area + coarse time bucket with weighted average dB', () {
    final result = aggregator.aggregate(
      threeInSameBucket(),
      window: TimeWindow.last24Hours,
      now: now,
    );
    expect(result, hasLength(1));
    final hotspot = result.single;
    expect(hotspot.areaCellId, '28.60_77.20');
    expect(hotspot.latitude, 28.60);
    expect(hotspot.longitude, 77.20);
    expect(hotspot.window, TimeWindow.last24Hours);
    expect(hotspot.windowStart, DateTime.utc(2026, 1, 2, 6));
    expect(hotspot.windowEnd, DateTime.utc(2026, 1, 2, 12));
    expect(hotspot.sampleCount, 20);
    expect(hotspot.sessionCount, 3);
    expect(hotspot.averageDb, closeTo(70, 0.01));
    expect(hotspot.hornEvents, 6);
    expect(hotspot.hasSufficientData, isTrue);
    expect(hotspot.confidence, HotspotConfidence.moderate);
    expect(hotspot.toMap(), isNot(contains('sessionIds')));
    expect(hotspot.toMap(), isNot(contains('route')));
  });

  test('separates broad areas and coarse time buckets', () {
    final result = aggregator.aggregate(
      [
        ...threeInSameBucket(),
        ...threeInSameBucket(
          at: now.subtract(const Duration(hours: 7)),
          areaCellId: '28.62_77.22',
        ),
      ],
      window: TimeWindow.last24Hours,
      now: now,
    );
    expect(result, hasLength(2));
    expect(
      result.map((h) => h.id).toSet(),
      hasLength(2),
    );
    expect(result.map((h) => h.areaCellId).toSet(), {'28.60_77.20', '28.62_77.22'});
  });

  test('7-day view uses 1-day buckets', () {
    final result = aggregator.aggregate(
      threeInSameBucket(at: DateTime.utc(2026, 1, 1, 15)),
      window: TimeWindow.last7Days,
      now: now,
    );
    expect(result, hasLength(1));
    expect(result.single.window, TimeWindow.last7Days);
    expect(result.single.windowStart, DateTime.utc(2026, 1, 1, 0));
    expect(result.single.windowEnd, DateTime.utc(2026, 1, 2, 0));
  });

  test('respects the 24-hour window and rejects fine-grained cell IDs', () {
    final old = aggregator.aggregate(
      threeInSameBucket(at: now.subtract(const Duration(hours: 25))),
      window: TimeWindow.last24Hours,
      now: now,
    );
    expect(old, isEmpty);

    // Legacy fine-precision cells are never aggregated or shared.
    final fine = aggregator.aggregate(
      threeInSameBucket(areaCellId: '28.6139_77.2090'),
      window: TimeWindow.last24Hours,
      now: now,
    );
    expect(fine, isEmpty);
  });

  test('shareable aggregates require explicit opt-in and contain only aggregates', () {
    final sessions = threeInSameBucket();
    expect(
      aggregator.buildShareableAggregates(
        sessions,
        aggregationOptIn: false,
        window: TimeWindow.last24Hours,
        now: now,
      ),
      isEmpty,
    );
    final shared = aggregator.buildShareableAggregates(
      sessions,
      aggregationOptIn: true,
      window: TimeWindow.last24Hours,
      now: now,
    );
    expect(shared, hasLength(1));
    expect(shared.single.toMap().keys, {
      'areaCellId',
      'latitude',
      'longitude',
      'averageDb',
      'sampleCount',
      'sessionCount',
      'hornEvents',
      'window',
      'windowStart',
      'windowEnd',
      'updatedAt',
      'origin',
    });
  });
}
