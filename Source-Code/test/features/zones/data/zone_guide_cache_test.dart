import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/core/services/offline_cache.dart';
import 'package:honkless/features/zones/data/demo_zone_content.dart';
import 'package:honkless/features/zones/data/zone_guide_cache.dart';
import 'package:honkless/features/zones/domain/models/no_honking_zone.dart';

void main() {
  NoHonkingZone demoZone() => ZoneDemoContent.demonstrationFrom(
        <String, Object?>{
          'id': 'z-1',
          'name': 'City Hospital',
          'category': 'hospital',
          'latitude': 28.61,
          'longitude': 77.20,
          'radiusMeters': 150,
          'updatedAt': '2026-12-23T10:30:00Z',
        },
      );

  test('stores and reads a cached zone guide with last-updated label', () async {
    final cache = ZoneGuideCache(LocalOfflineCache(InMemoryLocalDatabase()));
    final cachedAt = DateTime.utc(2026, 12, 24, 11, 0);

    expect(await cache.read(), isNull);
    await cache.write([demoZone()], cachedAt: cachedAt);

    final guide = await cache.read();
    expect(guide, isNotNull);
    expect(guide!.cachedAt, cachedAt);
    expect(
      guide.lastUpdatedLabel,
      'Cached · last updated 2026-12-24 11:00 UTC',
    );
    expect(guide.zones, hasLength(1));
    expect(guide.zones.single.isDemonstration, isTrue);
    expect(guide.zones.single.origin, RecordOrigin.sample);
    expect(guide.zones.single.status, ZoneStatus.pending);
  });

  test('rejects malformed cached zone guide payloads', () async {
    final db = InMemoryLocalDatabase();
    final offline = LocalOfflineCache(db);
    await offline.write(ZoneGuideCache.key, <String, Object?>{'zones': 'bad'});
    final cache = ZoneGuideCache(offline);
    expect(() => cache.read(), throwsFormatException);
  });
}
