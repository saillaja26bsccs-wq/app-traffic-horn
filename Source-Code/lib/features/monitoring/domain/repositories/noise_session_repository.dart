import '../models/noise_session.dart';

abstract class NoiseSessionRepository {
  Future<void> saveSession(NoiseSession session);
  Future<List<NoiseSession>> getRecentSessions({int limit = 50});
  Future<void> deleteAll();
}

/// User-controlled edits and deletions of locally stored measurement summaries.
///
/// Only the optional personal [NoiseSession.label] and optional coarse
/// [NoiseSession.areaCellId] may be changed; derived numeric estimates, UTC
/// timestamps, validity and provenance stay immutable so history and rewards
/// remain auditable.
abstract class UserDataSessionRepository extends NoiseSessionRepository {
  Future<void> updateSession(
    String id, {
    required String? label,
    required bool clearLabel,
    required bool clearAreaCell,
  });

  Future<void> deleteSession(String id);
}
