import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/app_strings.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/core/services/offline_cache.dart';
import 'package:honkless/core/theme/app_theme.dart';
import 'package:honkless/features/zones/data/demo_zone_content.dart';
import 'package:honkless/features/zones/data/zone_guide_cache.dart';
import 'package:honkless/features/zones/data/local_saved_zone_repository.dart';
import 'package:honkless/features/zones/domain/models/no_honking_zone.dart';
import 'package:honkless/features/zones/domain/repositories/zone_repository.dart';
import 'package:honkless/features/zones/presentation/screens/zones_screen.dart';

final _updatedAt = DateTime.utc(2026, 1, 1);

NoHonkingZone _zone({
  required String id,
  required String name,
  required ZoneCategory category,
  double latitude = 28.61,
  double longitude = 77.21,
  ZoneStatus status = ZoneStatus.pending,
  String? source,
  String? verifier,
  DateTime? verifiedAt,
  RecordOrigin origin = RecordOrigin.sample,
}) =>
    NoHonkingZone(
      id: id,
      name: name,
      category: category,
      latitude: latitude,
      longitude: longitude,
      radiusMeters: 120,
      ruleText: origin.isIllustrative
          ? ZoneDemoContent.ruleText
          : 'Attributed no-honking rule text',
      status: status,
      source: source ??
          (origin.isIllustrative
              ? ZoneDemoContent.source
              : 'Municipal traffic authority notice'),
      verifier: verifier,
      verifiedAt: verifiedAt,
      updatedAt: _updatedAt,
      origin: origin,
    );

Widget _pump(Widget child) => MaterialApp(theme: AppTheme.light(), home: child);

class _StubZoneRepository implements ZoneRepository {
  _StubZoneRepository(this.zones, {this.error});

  final List<NoHonkingZone> zones;
  final Object? error;
  int calls = 0;

  @override
  Future<List<NoHonkingZone>> listZones() async {
    calls++;
    if (error != null) throw error!;
    return zones;
  }
}

class _DelayedZoneRepository implements ZoneRepository {
  final Completer<List<NoHonkingZone>> completer = Completer();

  @override
  Future<List<NoHonkingZone>> listZones() => completer.future;
}

class _FailOnceZoneRepository implements ZoneRepository {
  _FailOnceZoneRepository(this.zones);

  final List<NoHonkingZone> zones;
  int calls = 0;

  @override
  Future<List<NoHonkingZone>> listZones() async {
    calls++;
    if (calls == 1) throw StateError('seed asset missing');
    return zones;
  }
}

void main() {
  testWidgets('shows loading then map details with source and last updated',
      (tester) async {
    final repository = _DelayedZoneRepository();
    await tester.pumpWidget(
      _pump(ZonesScreen(repository: repository, showMapTiles: false)),
    );
    await tester.pump();
    expect(find.text('Loading no-honking zones…'), findsOneWidget);

    repository.completer.complete([
      _zone(
        id: 'demo-hospital-area',
        name: 'Demonstration: Hospital area (example)',
        category: ZoneCategory.hospital,
      ),
      _zone(
        id: 'demo-school-area',
        name: 'Demonstration: School area (example)',
        category: ZoneCategory.school,
        latitude: 28.62,
        longitude: 77.20,
      ),
    ]);
    await tester.pumpAndSettle();

    expect(find.text('Loading no-honking zones…'), findsNothing);
    expect(find.text('Informational only'), findsOneWidget);
    expect(find.text('Demonstration entries'), findsOneWidget);
    expect(find.text(AppStrings.zoneDemoNotice), findsOneWidget);
    expect(find.text('Demo'), findsWidgets);
    expect(find.text('Demonstration: Hospital area (example)'), findsOneWidget);
    expect(find.text('Hospital area'), findsWidgets);
    expect(
      find.textContaining('Source: Demonstration data (not an official source)'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Last updated: 2026-01-01 00:00 UTC'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Demonstration entry — not an official'),
      findsOneWidget,
    );
  });

  testWidgets('list view and category filters separate location types',
      (tester) async {
    final repository = _StubZoneRepository([
      _zone(
        id: 'h',
        name: 'Demonstration: Hospital area (example)',
        category: ZoneCategory.hospital,
      ),
      _zone(
        id: 's',
        name: 'Demonstration: School area (example)',
        category: ZoneCategory.school,
        latitude: 28.62,
        longitude: 77.20,
      ),
      _zone(
        id: 'o',
        name: 'Demonstration: Community location (example)',
        category: ZoneCategory.other,
        latitude: 28.60,
        longitude: 77.22,
      ),
    ]);
    await tester.pumpWidget(
      _pump(ZonesScreen(repository: repository, showMapTiles: false)),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('List'));
    await tester.pumpAndSettle();
    expect(find.text('Demonstration: Hospital area (example)'), findsOneWidget);
    expect(find.text('Demonstration: School area (example)'), findsOneWidget);
    expect(find.text('Demonstration: Community location (example)'), findsOneWidget);

    await tester.tap(find.text('Hospitals'));
    await tester.pumpAndSettle();
    expect(find.text('Demonstration: Hospital area (example)'), findsOneWidget);
    expect(find.text('Demonstration: School area (example)'), findsNothing);

    await tester.tap(find.text('All'));
    await tester.pumpAndSettle();
    expect(find.text('Demonstration: School area (example)'), findsOneWidget);
  });

  testWidgets('shows exact error message with retry', (tester) async {
    final repository = _FailOnceZoneRepository([
      _zone(
        id: 'h',
        name: 'Demonstration: Hospital area (example)',
        category: ZoneCategory.hospital,
      ),
    ]);
    await tester.pumpWidget(
      _pump(ZonesScreen(repository: repository, showMapTiles: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Unable to load zones'), findsOneWidget);
    expect(find.textContaining('seed asset missing'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Demonstration: Hospital area (example)'), findsOneWidget);
  });

  testWidgets('shows no-data state without inventing restrictions',
      (tester) async {
    final repository = _StubZoneRepository(const []);
    await tester.pumpWidget(
      _pump(ZonesScreen(repository: repository, showMapTiles: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('No zones listed'), findsOneWidget);
    expect(find.textContaining('attributed official sources'), findsOneWidget);
    expect(find.text('Demonstration entries'), findsNothing);
  });

  testWidgets('verified official zone shows attribution and no demo label',
      (tester) async {
    final repository = _StubZoneRepository([
      _zone(
        id: 'official-1',
        name: 'Attributed hospital zone',
        category: ZoneCategory.hospital,
        status: ZoneStatus.verified,
        source: 'Municipal traffic authority notice 42/2026',
        verifier: 'City traffic office',
        verifiedAt: DateTime.utc(2026, 12, 23, 10),
        origin: RecordOrigin.userGenerated,
      ),
    ]);
    await tester.pumpWidget(
      _pump(ZonesScreen(repository: repository, showMapTiles: false)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Verified'), findsWidgets);
    expect(find.text('Demo'), findsNothing);
    expect(
      find.textContaining('Source: Municipal traffic authority notice 42/2026'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Last updated: 2026-01-01 00:00 UTC'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Verified by City traffic office on 2026-12-23 10:00 UTC'),
      findsOneWidget,
    );
  });

  testWidgets('bookmarking a zone stores only a minimal reference',
      (tester) async {
    final db = InMemoryLocalDatabase();
    final bookmarks = LocalSavedZoneRepository(db);
    var openedSavedPlaces = 0;
    final repository = _StubZoneRepository([
      _zone(
        id: 'demo-hospital-area',
        name: 'Demonstration: Hospital area (example)',
        category: ZoneCategory.hospital,
      ),
    ]);
    await tester.pumpWidget(
      _pump(ZonesScreen(
        repository: repository,
        bookmarkRepository: bookmarks,
        onOpenSavedPlaces: () => openedSavedPlaces++,
        showMapTiles: false,
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text('Save place'), findsOneWidget);
    expect(find.text('View saved places'), findsOneWidget);

    await tester.tap(find.text('Save place'));
    await tester.pumpAndSettle();

    final rows = await db.getAll('zone_bookmarks');
    expect(rows, hasLength(1));
    expect(rows.single['zoneId'], 'demo-hospital-area');
    expect(rows.single.containsKey('latitude'), isFalse);
    expect(find.text('Saved place · remove'), findsOneWidget);

    await tester.tap(find.text('View saved places'));
    expect(openedSavedPlaces, 1);

    await tester.tap(find.text('Saved place · remove'));
    await tester.pumpAndSettle();
    expect(await bookmarks.listBookmarks(), isEmpty);
    expect(find.text('Save place'), findsOneWidget);
  });

  testWidgets('malformed zone data falls back to exact labelled cached guide',
      (tester) async {
    final cache = ZoneGuideCache(
      LocalOfflineCache(InMemoryLocalDatabase()),
    );
    await cache.write(
      [
        _zone(
          id: 'demo-hospital-area',
          name: 'Demonstration: Hospital area (example)',
          category: ZoneCategory.hospital,
        ),
      ],
      cachedAt: _updatedAt,
    );
    final repository = _StubZoneRepository(
      const [],
      error: const FormatException('seed_data.json: zones[0] missing name'),
    );

    await tester.pumpWidget(
      _pump(ZonesScreen(
        repository: repository,
        guideCache: cache,
        showMapTiles: false,
      )),
    );
    await tester.pumpAndSettle();

    expect(find.text('Cached data · not live'), findsOneWidget);
    expect(find.textContaining('2026-01-01 00:00 UTC'), findsOneWidget);
    expect(find.textContaining('zones[0] missing name'), findsOneWidget);
    expect(find.textContaining('Delete local data'), findsOneWidget);
    expect(find.text('Demonstration: Hospital area (example)'), findsOneWidget);
    expect(find.text('Unable to load zones'), findsNothing);
  });

  testWidgets('tile service errors show exact message and list view fallback',
      (tester) async {
    final repository = _StubZoneRepository([
      _zone(
        id: 'demo-hospital-area',
        name: 'Demonstration: Hospital area (example)',
        category: ZoneCategory.hospital,
      ),
    ]);
    await tester.pumpWidget(
      _pump(ZonesScreen(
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
    expect(find.text('Demonstration: Hospital area (example)'), findsOneWidget);
  });
}
