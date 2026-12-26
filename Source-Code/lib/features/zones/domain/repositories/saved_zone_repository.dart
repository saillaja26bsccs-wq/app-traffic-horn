import '../models/saved_zone_bookmark.dart';

/// Minimal local storage for user-bookmarked no-honking zones.
abstract class SavedZoneRepository {
  Future<List<SavedZoneBookmark>> listBookmarks();
  Future<bool> hasBookmark(String zoneId);
  /// Saves a bookmark once; if [zoneId] is already bookmarked, only an
  /// explicitly provided personal [SavedZoneBookmark.label] is updated.
  Future<void> saveBookmark(SavedZoneBookmark bookmark);
  Future<void> deleteBookmark(String zoneId);
  Future<void> deleteAll();
}
