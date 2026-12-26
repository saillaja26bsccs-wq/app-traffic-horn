import '../../../core/services/local_storage.dart';
import '../domain/models/noise_session.dart';
import '../domain/repositories/noise_session_repository.dart';

/// Local-first session repository backed by [LocalDatabase].
/// Stores only numeric summaries, an optional short personal label and an
/// optional coarse [NoiseSession.areaCellId]. Illustrative demo/sample sessions
/// are never persisted as user data, and raw audio is never stored.
class LocalNoiseSessionRepository implements UserDataSessionRepository {
  static const _collection = 'noise_sessions';

  const LocalNoiseSessionRepository(this._database);

  final LocalDatabase _database;

  @override
  Future<void> deleteAll() async {
    final rows = await _database.getAll(_collection);
    for (final row in rows) {
      await _database.delete(_collection, row['id'] as String);
    }
  }

  @override
  Future<List<NoiseSession>> getRecentSessions({int limit = 50}) async {
    final sessions = (await _database.getAll(_collection))
        .map(NoiseSession.fromMap)
        .where((session) => session.isUserGenerated)
        .toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return sessions.take(limit).toList(growable: false);
  }

  @override
  Future<void> saveSession(NoiseSession session) async {
    if (!session.isUserGenerated) {
      throw ArgumentError.value(
        session.origin,
        'session.origin',
        'Only user-generated sessions may be stored as real data',
      );
    }
    await _database.put(_collection, session.id, session.toMap());
  }

  @override
  Future<void> updateSession(
    String id, {
    required String? label,
    required bool clearLabel,
    required bool clearAreaCell,
  }) async {
    final session = await _findUserSession(id);
    if (session == null) return;
    final trimmed = label?.trim();
    final cleanedLabel = trimmed == null || trimmed.isEmpty ? null : trimmed;
    final updated = session.copyWith(
      label: cleanedLabel,
      clearLabel: clearLabel || cleanedLabel == null,
      clearAreaCell: clearAreaCell,
    );
    // Only user-editable fields are written; numeric values and timestamps stay
    // byte-for-byte identical to the original session.
    await _database.put(_collection, id, updated.toMap());
  }

  @override
  Future<void> deleteSession(String id) async {
    final session = await _findUserSession(id);
    if (session == null) return;
    await _database.delete(_collection, id);
  }

  Future<NoiseSession?> _findUserSession(String id) async {
    for (final row in await _database.getAll(_collection)) {
      if (row['id'] != id) continue;
      final session = NoiseSession.fromMap(row);
      return session.isUserGenerated ? session : null;
    }
    return null;
  }
}
