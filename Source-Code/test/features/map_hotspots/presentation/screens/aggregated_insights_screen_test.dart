import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/app_strings.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/theme/app_theme.dart';
import 'package:honkless/core/utils/geo_cell_utils.dart';
import 'package:honkless/features/map_hotspots/data/demo_insights_repository.dart';
import 'package:honkless/features/map_hotspots/domain/models/noise_hotspot.dart';
import 'package:honkless/features/map_hotspots/domain/models/time_window.dart';
import 'package:honkless/features/map_hotspots/domain/repositories/hotspot_repository.dart';
import 'package:honkless/features/map_hotspots/presentation/screens/aggregated_insights_screen.dart';

final _now = DateTime.utc(2026, 12, 23, 10, 30);

NoiseHotspot _hotspot({
  String cellId = '28.61_77.21',
  double averageDb = 66,
  int sampleCount = 24,
  int sessionCount = 3,
  DateTime? windowStart,
  RecordOrigin origin = RecordOrigin.userGenerated,
}) {
  final center = GeoCellUtils.centerForCellId(cellId)!;
  final start = windowStart ?? DateTime.utc(2026, 12, 23, 0);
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

Widget _pump(Widget child) => MaterialApp(
      theme: AppTheme.light(),
      home: child,
    );

Finder _filterChip(String label) => find.descendant(
      of: find.byType(FilterChip),
      matching: find.text(label),
    );

class _StubHotspotRepository implements HotspotRepository {
  _StubHotspotRepository(this.hotspots, {this.error});

  final List<NoiseHotspot> hotspots;
  final Object? error;
  TimeWindow? lastWindow;

  @override
  Future<List<NoiseHotspot>> getHotspots(TimeWindow window) async {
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
  testWidgets('shows loading, survey disclaimer, privacy notice and trend rows',
      (tester) async {
    final repository = _DelayedHotspotRepository();
    await tester.pumpWidget(
      _pump(AggregatedInsightsScreen(repository: repository)),
    );
    await tester.pump();
    expect(find.text('Loading aggregated insights…'), findsOneWidget);

    repository.completer.complete([
      _hotspot(averageDb: 66, windowStart: DateTime.utc(2026, 12, 22, 18)),
      _hotspot(averageDb: 78, sampleCount: 64, sessionCount: 7,
          windowStart: DateTime.utc(2026, 12, 23, 0)),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('Loading aggregated insights…'), findsNothing);
    expect(find.text('Not an official city noise survey'), findsWidgets);
    expect(
      find.textContaining('NOT an official city noise survey'),
      findsWidgets,
    );
    expect(find.text('No personal identifiers or exact paths'), findsWidgets);
    expect(find.textContaining('No names, accounts, device IDs'), findsWidgets);
    expect(find.text('Rising across periods'), findsOneWidget);
    expect(find.text('Area 28.61_77.21'), findsOneWidget);
    expect(find.textContaining('24 hours bucket ·'), findsWidgets);
    expect(find.textContaining('samples'), findsWidgets);
    expect(find.textContaining('Moderate coverage'), findsWidgets);
    expect(find.textContaining('sample coverage'), findsWidgets);
    expect(find.text('About these insights'), findsOneWidget);
  });

  testWidgets('filters by period, coverage, band and area and clears filters',
      (tester) async {
    final repository = _StubHotspotRepository([
      _hotspot(cellId: '28.61_77.21', averageDb: 78,
          sampleCount: 120, sessionCount: 8),
      _hotspot(cellId: '28.62_77.20', averageDb: 60,
          sampleCount: 30, sessionCount: 4),
    ]);
    await tester.pumpWidget(
      _pump(AggregatedInsightsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Area 28.61_77.21'), findsOneWidget);
    expect(find.text('Area 28.62_77.20'), findsOneWidget);

    // Time period filter triggers a fresh aggregate load.
    await tester.tap(find.text('7 days'));
    await tester.pumpAndSettle();
    expect(repository.lastWindow, TimeWindow.last7Days);

    // Coverage filter: High coverage only keeps the first area.
    await tester.tap(_filterChip('High coverage'));
    await tester.pumpAndSettle();
    expect(find.text('Area 28.61_77.21'), findsOneWidget);
    expect(find.text('Area 28.62_77.20'), findsNothing);
    expect(find.text('Clear filters'), findsOneWidget);

    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    expect(find.text('Area 28.62_77.20'), findsOneWidget);

    // Noise band filter: Moderate (60 dB rel.) only keeps the second area.
    await tester.tap(_filterChip('Moderate'));
    await tester.pumpAndSettle();
    expect(find.text('Area 28.61_77.21'), findsNothing);
    expect(find.text('Area 28.62_77.20'), findsOneWidget);

    // Broad area dropdown filter.
    await tester.tap(find.text('Clear filters'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(DropdownButtonFormField<String?>));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(DropdownMenuItem<String?>),
        matching: find.text('Area 28.62_77.20'),
      ).last,
    );
    await tester.pumpAndSettle();
    expect(find.text('Area 28.61_77.21'), findsNothing);
    expect(find.text('Area 28.62_77.20'), findsWidgets);
  });

  testWidgets('illustrative demo preview is isolated from real aggregates',
      (tester) async {
    final repository = _StubHotspotRepository(const []);
    final demoRepository = DemoInsightsRepository(clock: () => _now);
    await tester.pumpWidget(
      _pump(AggregatedInsightsScreen(
        repository: repository,
        demoRepository: demoRepository,
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text('No aggregated insights yet'), findsOneWidget);
    await tester.tap(find.text('View illustrative demo insights').first);
    await tester.pumpAndSettle();

    expect(find.text('Illustrative demo insights'), findsWidgets);
    expect(find.text(AppStrings.insightsDemoNotice), findsWidgets);
    expect(find.text('Demo'), findsWidgets);
    expect(find.text('Rising across periods'), findsOneWidget);
    expect(find.text('Falling across periods'), findsOneWidget);
    expect(find.text('Steady across periods'), findsOneWidget);

    await tester.tap(find.text('Back to my aggregated data'));
    await tester.pumpAndSettle();
    expect(find.text('No aggregated insights yet'), findsOneWidget);
  });

  testWidgets('shows empty, filtered-empty and exact error with retry',
      (tester) async {
    final repository = _FailOnceRepository([
      _hotspot(cellId: '28.61_77.21', averageDb: 78,
          sampleCount: 64, sessionCount: 7),
    ]);
    await tester.pumpWidget(
      _pump(AggregatedInsightsScreen(repository: repository)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unable to load insights'), findsOneWidget);
    expect(find.textContaining('local database unavailable'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Area 28.61_77.21'), findsOneWidget);

    // Filter that excludes all buckets shows a distinct empty state.
    await tester.tap(_filterChip('High coverage'));
    await tester.pumpAndSettle();
    expect(find.text('No insights match these filters'), findsOneWidget);
    expect(find.text('Clear filters'), findsWidgets);
  });
}
