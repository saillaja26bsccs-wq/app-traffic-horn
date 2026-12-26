/// Offline-first local storage boundary.
///
/// Feature repositories depend on this interface, never on a concrete plugin.
/// Rows are simple maps so each feature owns its own serialization/format.
abstract class LocalDatabase {
  Future<void> initialize();

  Future<void> put(String collection, String id, Map<String, Object?> values);

  Future<List<Map<String, Object?>>> getAll(String collection);

  Future<void> delete(String collection, String id);

  /// Removes all collections (used by privacy "Delete local data").
  Future<void> clear();
}
