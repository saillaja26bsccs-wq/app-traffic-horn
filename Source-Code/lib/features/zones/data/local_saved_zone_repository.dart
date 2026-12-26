import '../../../core/services/local_storage.dart';
import '../domain/models/saved_zone_bookmark.dart';
import '../domain/repositories/saved_zone_repository.dart';

/// Persists only [SavedZoneBookmark] rows (zone ID, optional personal label,
/// UTC save time) in the `zone_bookmarks` collection. Zone coordinates,
/// attribution and rules are never copied into bookmarks.
class LocalSavedZoneRepository implements SavedZoneRepository {
  static const _collection = 'zone_bookmarks';

  const LocalSavedZoneRepository(this._database);

  final LocalDatabase _database;

  @override
  Future<List<SavedZoneBookmark>> listBookmarks() async {
    final bookmarks = (await _database.getAll(_collection))
        .map(SavedZoneBookmark.fromMap)
        .toList()
      ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
    return List<SavedZoneBookmark>.unmodifiable(bookmarks);
  }

  @override
  Future<bool> hasBookmark(String zoneId) async {
    for (final row in await _database.getAll(_collection)) {
      if (row['zoneId'] == zoneId) return true;
    }
    return false;
  }

  @override
  Future<void> saveBookmark(SavedZoneBookmark bookmark) async {
    final existing = await _find(bookmark.zoneId);
    final toStore = existing == null
        ? bookmark
        : existing.copyWith(
            label: bookmark.label,
            clearLabel: bookmark.label == null,
          );
    await _database.put(_collection, toStore.id, toStore.toMap());
  }

  @override
  Future<void> deleteBookmark(String zoneId) async {
    await _database.delete(_collection, 'bookmark:$zoneId');
  }

  @override
  Future<void> deleteAll() async {
    final rows = await _database.getAll(_collection);
    for (final row in rows) {
      final zoneId = row['zoneId'] as String?;
      if (zoneId != null) {
        await _database.delete(_collection, 'bookmark:$zoneId');
      }
    }
  }

  Future<SavedZoneBookmark?> _find(String zoneId) async {
    for (final row in await _database.getAll(_collection)) {
      if (row['zoneId'] == zoneId) return SavedZoneBookmark.fromMap(row);
    }
    return null;
  }
}
