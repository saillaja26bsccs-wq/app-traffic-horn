import '../models/model_validation.dart';
import '../utils/utc_time_format.dart';
import 'local_storage.dart';

/// One locally cached snapshot of a specific, identified query.
///
/// [cachedAt] is the UTC time the snapshot was last successfully refreshed —
/// never the time of an active network fetch or a fabricated "current" label.
/// Callers must only reuse a snapshot for the exact same key (source, scope and
/// time period); they must never substitute unrelated or demo content for
/// missing live information.
class CachedSnapshot {
  const CachedSnapshot({
    required this.key,
    required this.payload,
    required this.cachedAt,
  });

  factory CachedSnapshot.fromMap(Map<String, Object?> map) => CachedSnapshot(
        key: ModelValidation.nonEmptyString(map['key'], 'key'),
        payload: ModelValidation.map(map['payload'], 'payload'),
        cachedAt: ModelValidation.timestamp(map['cachedAt'], 'cachedAt'),
      );

  final String key;
  final Map<String, Object?> payload;
  final DateTime cachedAt;

  String get lastUpdatedLabel => UtcTimeFormat.label(cachedAt);

  Map<String, Object?> toMap() => <String, Object?>{
        'key': key,
        'cachedAt': cachedAt.toUtc().toIso8601String(),
        'payload': payload,
      };
}

/// Local-only storage boundary for previously loaded guides and summaries.
abstract class OfflineCache {
  /// Returns the snapshot for [key], or `null` if none is stored.
  /// Throws [FormatException] if the stored row is invalid.
  Future<CachedSnapshot?> read(String key);

  /// Stores [payload] for [key] with [cachedAt] (defaults to current UTC time).
  Future<void> write(
    String key,
    Map<String, Object?> payload, {
    DateTime? cachedAt,
  });

  Future<void> remove(String key);
}

/// [OfflineCache] backed by the app's existing `LocalDatabase`.
///
/// Stored under the `offline_cache` collection, so the Settings "Clear local
/// data" action removes all cached summaries and guides with the rest of the
/// local user data. No network calls or accounts are involved.
class LocalOfflineCache implements OfflineCache {
  static const String collection = 'offline_cache';
  static final RegExp _validKey = RegExp(r'^[A-Za-z0-9_.:-]{1,120}$');

  LocalOfflineCache(this._database);

  final LocalDatabase _database;

  static void validateKey(String key) {
    if (!_validKey.hasMatch(key)) {
      throw FormatException('Invalid offline cache key: $key');
    }
  }

  @override
  Future<CachedSnapshot?> read(String key) async {
    validateKey(key);
    final rows = await _database.getAll(collection);
    for (final row in rows) {
      if (row['key'] == key) return CachedSnapshot.fromMap(row);
    }
    return null;
  }

  @override
  Future<void> write(
    String key,
    Map<String, Object?> payload, {
    DateTime? cachedAt,
  }) async {
    validateKey(key);
    final snapshot = CachedSnapshot(
      key: key,
      payload: payload,
      cachedAt: (cachedAt ?? DateTime.now()).toUtc(),
    );
    await _database.put(collection, key, snapshot.toMap());
  }

  @override
  Future<void> remove(String key) async {
    validateKey(key);
    await _database.delete(collection, key);
  }
}
