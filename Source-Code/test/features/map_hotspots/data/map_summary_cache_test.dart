import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/core/services/offline_cache.dart';
import 'package:honkless/core/utils/geo_cell_utils.dart';
import 'package:honkless/features/map_hotspots/data/map_summary_cache.dart';
import 'package:honkless/features/map_hotspots/domain/models/noise_hotspot.dart';
import 'package:honkless/features/map_hotspots/domain/models/time_window.dart';

NoiseHotspot _hotspot({
  required TimeWindow window,
  required RecordOrigin origin,
}) {
  const cellId = '28.61_77.21';
  final center = GeoCellUtils.centerForCellId(cellId)!;
  return NoiseHotspot(
    areaCellId: cellId,
    latitude: center.lat,
    longitude: center.lng,
    averageDb: 72.5,
    sampleCount: 40,
    sessionCount: 4,
    hornEvents: 2,
    windowStart: DateTime.utc(2026, 12, 24, 0),
    windowEnd: DateTime.utc(2026, 12, 24, 10),
    updatedAt: DateTime.utc(2026, 12, 24, 10),
    window: window,
    origin: origin,
  );
}

void main() {
  test('returns cached summary only for the exact scope and window', () async {
    final cache = MapSummaryCache(LocalOfflineCache(InMemoryLocalDatabase()));
    final cachedAt = DateTime.utc(2026, 12, 24, 10, 30);
    final realHotspot = _hotspot(
      window: TimeWindow.last24Hours,
      origin: RecordOrigin.userGenerated,
    );
    await cache.write(
      MapSummaryScope.mapReal,
      TimeWindow.last24Hours,
      [realHotspot],
      cachedAt: cachedAt,
    );

    final exact = await cache.read(
      MapSummaryScope.mapReal,
      TimeWindow.last24Hours,
    );
    expect(exact, isNotNull);
    expect(exact!.hotspots.single.id, realHotspot.id);
    expect(exact.cachedAt, cachedAt);
    expect(exact.lastUpdatedLabel,
        'Cached · last updated 2026-12-24 10:30 UTC');

    expect(
      await cache.read(MapSummaryScope.mapReal, TimeWindow.last7Days),
      isNull,
    );
    expect(
      await cache.read(MapSummaryScope.mapDemo, TimeWindow.last24Hours),
      isNull,
    );
    expect(
      await cache.read(MapSummaryScope.insightsReal, TimeWindow.last24Hours),
      isNull,
    );
  });

  test('real and demo caches never mix or substitute demo for real', () async {
    final cache = MapSummaryCache(LocalOfflineCache(InMemoryLocalDatabase()));
    final demoHotspots = [
      _hotspot(window: TimeWindow.last24Hours, origin: RecordOrigin.demo),
    ];
    await cache.write(
      MapSummaryScope.mapDemo,
      TimeWindow.last24Hours,
      demoHotspots,
      cachedAt: DateTime.utc(2026, 12, 24, 8),
    );

    expect(
      await cache.read(MapSummaryScope.mapReal, TimeWindow.last24Hours),
      isNull,
    );
    final demo = await cache.read(
      MapSummaryScope.mapDemo,
      TimeWindow.last24Hours,
    );
    expect(demo!.hotspots, isNotEmpty);
    expect(demo.hotspots.every((h) => h.origin.isIllustrative), isTrue);

    expect(
      () => cache.write(
        MapSummaryScope.mapReal,
        TimeWindow.last24Hours,
        demoHotspots,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('corrupt cached summary throws instead of showing stale garbage',
      () async {
    final db = InMemoryLocalDatabase();
    final offline = LocalOfflineCache(db);
    await offline.write(
      MapSummaryCache.keyFor(MapSummaryScope.mapReal, TimeWindow.last24Hours),
      <String, Object?>{'scope': 'mapReal'},
    );
    final cache = MapSummaryCache(offline);
    expect(
      () => cache.read(MapSummaryScope.mapReal, TimeWindow.last24Hours),
      throwsFormatException,
    );
  });
}
