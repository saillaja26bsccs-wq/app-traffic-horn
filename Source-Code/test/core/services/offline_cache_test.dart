import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/core/services/offline_cache.dart';

void main() {
  test('stores and reads a labeled snapshot with exact UTC last-updated time',
      () async {
    final db = InMemoryLocalDatabase();
    final cache = LocalOfflineCache(db);
    final cachedAt = DateTime.utc(2026, 12, 24, 9, 15);

    expect(await cache.read('zone_guide:bundled'), isNull);

    await cache.write(
      'zone_guide:bundled',
      <String, Object?>{'zones': <Object?>[]},
      cachedAt: cachedAt,
    );

    final snapshot = await cache.read('zone_guide:bundled');
    expect(snapshot, isNotNull);
    expect(snapshot!.key, 'zone_guide:bundled');
    expect(snapshot.cachedAt, cachedAt);
    expect(snapshot.lastUpdatedLabel,
        'Cached · last updated 2026-12-24 09:15 UTC');
    expect(snapshot.payload['zones'], isEmpty);
    expect(db.getAll(LocalOfflineCache.collection), isNotEmpty);
  });

  test('clear removes cached snapshots along with all local user data',
      () async {
    final db = InMemoryLocalDatabase();
    final cache = LocalOfflineCache(db);
    await cache.write('map_summary:mapReal:last24Hours', <String, Object?>{});
    await cache.remove('map_summary:mapReal:last24Hours');
    expect(await cache.read('map_summary:mapReal:last24Hours'), isNull);

    await cache.write('map_summary:mapReal:last7Days', <String, Object?>{});
    await db.clear();
    expect(await cache.read('map_summary:mapReal:last7Days'), isNull);
  });

  test('rejects invalid keys and malformed stored rows', () async {
    final db = InMemoryLocalDatabase();
    final cache = LocalOfflineCache(db);

    expect(
      () => cache.read('bad key/with spaces'),
      throwsA(isA<FormatException>()),
    );
    await db.put(
      LocalOfflineCache.collection,
      'zone_guide:bundled',
      <String, Object?>{'key': 'zone_guide:bundled'},
    );
    expect(() => cache.read('zone_guide:bundled'), throwsFormatException);
  });
}
