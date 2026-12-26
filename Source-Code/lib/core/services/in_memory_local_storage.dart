import 'local_storage.dart';

/// Non-persistent [LocalDatabase] for tests and web preview stubs.
class InMemoryLocalDatabase implements LocalDatabase {
  final Map<String, Map<String, Map<String, Object?>>> _store =
      <String, Map<String, Map<String, Object?>>>{};

  @override
  Future<void> initialize() async {}

  @override
  Future<void> put(String collection, String id, Map<String, Object?> values) async {
    (_store[collection] ??= <String, Map<String, Object?>>{})[id] =
        Map<String, Object?>.from(values);
  }

  @override
  Future<List<Map<String, Object?>>> getAll(String collection) async =>
      _store[collection]?.values
              .map((row) => Map<String, Object?>.from(row))
              .toList(growable: false) ??
          const <Map<String, Object?>>[];

  @override
  Future<void> delete(String collection, String id) async {
    _store[collection]?.remove(id);
  }

  @override
  Future<void> clear() async => _store.clear();
}

LocalDatabase createLocalDatabase() => InMemoryLocalDatabase();
