import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/app_strings.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/core/services/offline_cache.dart';
import 'package:honkless/core/theme/app_theme.dart';
import 'package:honkless/core/utils/geo_cell_utils.dart';
import 'package:honkless/features/map_hotspots/data/demo_hotspot_repository.dart';
import 'package:honkless/features/map_hotspots/data/map_summary_cache.dart';
import 'package:honkless/features/map_hotspots/domain/models/noise_hotspot.dart';
import 'package:honkless/features/map_hotspots/domain/models/time_window.dart';
import 'package:honkless/features/map_hotspots/domain/repositories/hotspot_repository.dart';
import 'package:honkless/features/map_hotspots/presentation/screens/noise_map_screen.dart';

final _now = DateTime.utc(2026, 12, 23, 10, 30);

NoiseHotspot _hotspot({
  String cellId = '28.61_77.21',
  double averageDb = 78.4,
  int sampleCount = 64,
  int sessionCount = 7,
  int hornEvents = 9,
  RecordOrigin origin = RecordOrigin.userGenerated,
}) {
  final center = GeoCellUtils.centerForCellId(cellId)!;
  return NoiseHotspot(
      areaCellId: cellId,
      latitude: center.lat,
      longitude: center.lng,
      averageDb: averageDb,
      sampleCount: sampleCount,
      sessionCount: sessionCount,
      hornEvents: hornEvents,
      window: TimeWindow.last24Hours,
      windowStart: DateTime.utc(2026, 12, 23, 6),
      windowEnd: DateTime.utc(2026, 12, 23, 10, 30),
      updatedAt: _now,
      origin: origin,
    );
}

Widget _pump(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      home: child,
    );

class _StubHotspotRepository implements HotspotRepository {
  _StubHotspotRepository(this.hotspots, {this.error});

  final List<NoiseHotspot> hotspots;
  final Object? error;
  int calls = 0;
  TimeWindow? lastWindow;

  @override
  Future<List<NoiseHotspot>> getHotspots(TimeWindow window) async {
    calls++;
    lastWindow = window;
    if (error != null) throw error!;
    return hotspots;
  }
}

class _DelayedHotspotRepository implements HotspotRepository {
  final Completer<List<NoiseHotspot>> completer = Completer();

  @override
  Future<List<NoiseHotspot>> getHotspots(TimeWindow window) =>
      completer.future;
}

class _FailOnceRepository implements HotspotRepository {
  _FailOnceRepository(this.hotspots);

  final List<NoiseHotspot> hotspots;
  int calls = 0;

  @override
  Future<List<NoiseHotspot>> getHotspots(TimeWindow window) async {
    calls++;
    if (calls == 1) throw StateError('local database unavailable');
    return hotspots;
  }
}

void main() {
  testWidgets('shows loading state, then map details for each hotspot',
      (tester) async {
    final repository = _DelayedHotspotRepository();
    await tester.pumpWidget(
      _pump(NoiseMapScreen(
        repository: repository,
        showMapTiles: false,
      )),
    );
    await tester.pump();
    expect(find.text('Loading aggregated hotspots…'), findsOneWidget);

    repository.completer.complete([
      _hotspot(),
      _hotspot(
        cellId: '28.62_77.20',
        averageDb: 71.2,
        sampleCount: 36,
        sessionCount: 4,
        hornEvents: 4,
      ),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('Loading aggregated hotspots…'), findsNothing);
    expect(find.text('Not proof of a noisy junction'), findsOneWidget);
    expect(find.text('Area 28.61_77.21'), findsOneWidget);
    expect(find.textContaining('64 samples'), findsOneWidget);
    expect(find.textContaining('7 sessions'), findsOneWidget);
    expect(find.textContaining('24 hours bucket'), findsOneWidget);
    expect(find.textContaining('High coverage'), findsOneWidget);
    expect(find.textContaining('sample coverage'), findsOneWidget);
    expect(find.textContaining('uncalibrated relative indication'), findsOneWidget);
  });

  testWidgets('list view displays all hotspots and respects time period',
      (tester) async {
    final repository = _StubHotspotRepository([
      _hotspot(),
      _hotspot(
        cellId: '28.62_77.20',
        averageDb: 71.2,
        sampleCount: 36,
        sessionCount: 4,
        hornEvents: 4,
      ),
    ]);
    await tester.pumpWidget(
      _pump(NoiseMapScreen(
        repository: repository,
        showMapTiles: false,
      )),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();
    expect(find.text('Area 28.61_77.21'), findsOneWidget);
    expect(find.text('Area 28.62_77.20'), findsOneWidget);
    expect(find.textContaining('Moderate coverage'), findsOneWidget);

    await tester.tap(find.text('7 days'));
    await tester.pumpAndSettle();
    expect(repository.lastWindow, TimeWindow.last7Days);
    expect(find.textContaining('7 days bucket'), findsWidgets);
  });

  testWidgets('shows exact error message with a working retry action',
      (tester) async {
    final repository = _FailOnceRepository([_hotspot()]);
    await tester.pumpWidget(
      _pump(NoiseMapScreen(
        repository: repository,
        showMapTiles: false,
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unable to load hotspots'), findsOneWidget);
    expect(find.textContaining('local database unavailable'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Area 28.61_77.21'), findsOneWidget);
  });

  testWidgets('no-data state offers clearly marked illustrative demo areas',
      (tester) async {
    final repository = _StubHotspotRepository(const []);
    final demoRepository = DemoHotspotRepository(clock: () => _now);
    await tester.pumpWidget(
      _pump(NoiseMapScreen(
        repository: repository,
        demoRepository: demoRepository,
        showMapTiles: false,
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text('No aggregated areas yet'), findsOneWidget);
    expect(find.text('Illustrative demo areas'), findsNothing);

    await tester.tap(find.text('View illustrative demo areas').first);
    await tester.pumpAndSettle();

    expect(find.text('Illustrative demo areas'), findsWidgets);
    expect(find.text(AppStrings.mapDemoNotice), findsOneWidget);
    expect(find.text('Demo'), findsWidgets);
    expect(find.text('Area 28.61_77.21'), findsOneWidget);
    expect(find.textContaining('not your measurements'), findsWidgets);
    expect(find.textContaining('64 samples'), findsOneWidget);
    expect(find.textContaining('7 sessions'), findsOneWidget);

    await tester.tap(find.text('Back to my data'));
    await tester.pumpAndSettle();
    expect(find.text('No aggregated areas yet'), findsOneWidget);
  });

  testWidgets('single reading is labelled low coverage and never proof',
      (tester) async {
    final repository = _StubHotspotRepository([
      _hotspot(
        averageDb: 98,
        sampleCount: 1,
        sessionCount: 1,
        hornEvents: 1,
        origin: RecordOrigin.sample,
      ),
    ]);
    await tester.pumpWidget(
      _pump(NoiseMapScreen(
        repository: repository,
        showMapTiles: false,
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text('Low coverage'), findsWidgets);
    expect(find.text('Sample'), findsWidgets);
    expect(find.textContaining('never proof that a junction is noisy'), findsWidgets);
    expect(find.text('Enough data'), findsNothing);
  });

  testWidgets('malformed live data falls back to exact labelled cached summary',
      (tester) async {
    final cache = MapSummaryCache(
      LocalOfflineCache(InMemoryLocalDatabase()),
    );
    await cache.write(
      MapSummaryScope.mapReal,
      TimeWindow.last24Hours,
      [_hotspot()],
      cachedAt: _now,
    );
    final repository = _StubHotspotRepository(
      const [],
      error: const FormatException('collection hotspots: record 3 bad JSON'),
    );

    await tester.pumpWidget(
      _pump(NoiseMapScreen(
        repository: repository,
        summaryCache: cache,
        showMapTiles: false,
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cached data · not live'), findsOneWidget);
    expect(find.textContaining('2026-12-23 10:30 UTC'), findsOneWidget);
    expect(find.textContaining('record 3 bad JSON'), findsOneWidget);
    expect(find.textContaining('Delete local data'), findsOneWidget);
    expect(find.text('Area 28.61_77.21'), findsOneWidget);
    expect(find.text('Unable to load hotspots'), findsNothing);
  });

  testWidgets('tile service errors show exact message and list view fallback',
      (tester) async {
    final repository = _StubHotspotRepository([_hotspot()]);
    await tester.pumpWidget(
      _pump(NoiseMapScreen(
        repository: repository,
        showMapTiles: true,
        tileUrlTemplate: 'http://127.0.0.1:1/{z}/{x}/{y}.png',
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text('Background map tiles unavailable'), findsOneWidget);
    expect(find.text('Retry map tiles'), findsOneWidget);
    expect(find.text('Use list view'), findsOneWidget);

    await tester.tap(find.text('Use list view'));
    await tester.pumpAndSettle();
    expect(find.text('Area 28.61_77.21'), findsOneWidget);
  });
}
