import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/models/model_validation.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/zones/data/local_saved_zone_repository.dart';
import 'package:honkless/features/zones/domain/models/saved_zone_bookmark.dart';

void main() {
  test('stores only zone ID, optional label and UTC save time', () async {
    final db = InMemoryLocalDatabase();
    final repo = LocalSavedZoneRepository(db);
    final savedAt = DateTime.utc(2026, 6, 1, 9, 30);
    await repo.saveBookmark(
      SavedZoneBookmark(
        zoneId: 'demo-hospital-area',
        label: 'Near clinic',
        savedAt: savedAt,
      ),
    );

    final rows = await db.getAll('zone_bookmarks');
    expect(rows, hasLength(1));
    expect(rows.single, <String, Object?>{
      'zoneId': 'demo-hospital-area',
      'label': 'Near clinic',
      'savedAt': '2026-06-01T09:30:00.000Z',
    });
    expect(rows.single.containsKey('latitude'), isFalse);
    expect(rows.single.containsKey('longitude'), isFalse);
    expect(rows.single.containsKey('ruleText'), isFalse);
    expect(rows.single.containsKey('source'), isFalse);
    expect(await repo.hasBookmark('demo-hospital-area'), isTrue);
    expect(await repo.hasBookmark('other-zone'), isFalse);
  });

  test('re-saving a bookmark preserves original save time and updates label',
      () async {
    final db = InMemoryLocalDatabase();
    final repo = LocalSavedZoneRepository(db);
    final first = DateTime.utc(2026, 6, 1, 9, 30);
    await repo.saveBookmark(
      SavedZoneBookmark(zoneId: 'z1', label: 'First', savedAt: first),
    );
    await repo.saveBookmark(
      SavedZoneBookmark(
        zoneId: 'z1',
        label: 'Renamed',
        savedAt: DateTime.utc(2027, 1, 1),
      ),
    );

    final bookmarks = await repo.listBookmarks();
    expect(bookmarks, hasLength(1));
    expect(bookmarks.single.label, 'Renamed');
    expect(bookmarks.single.savedAt, first);
  });

  test('removes personal label, deletes a bookmark and clears all', () async {
    final db = InMemoryLocalDatabase();
    final repo = LocalSavedZoneRepository(db);
    await repo.saveBookmark(
      SavedZoneBookmark(zoneId: 'z1', label: 'A', savedAt: DateTime.utc(2026)),
    );
    await repo.saveBookmark(
      SavedZoneBookmark(zoneId: 'z2', savedAt: DateTime.utc(2026, 2)),
    );

    await repo.saveBookmark(
      SavedZoneBookmark(zoneId: 'z1', savedAt: DateTime.utc(2027)),
    );
    expect((await repo.listBookmarks()).single.label, isNull);

    await repo.deleteBookmark('z1');
    expect((await repo.listBookmarks()).map((b) => b.zoneId), ['z2']);

    await repo.deleteAll();
    expect(await db.getAll('zone_bookmarks'), isEmpty);
  });

  test('rejects overlong labels and empty zone IDs', () {
    expect(
      () => SavedZoneBookmark(
        zoneId: 'z1',
        label: 'x' * (ModelValidation.maxPersonalLabelLength + 1),
      ),
      throwsFormatException,
    );
    expect(
      () => SavedZoneBookmark(zoneId: '   '),
      throwsFormatException,
    );
  });
}
