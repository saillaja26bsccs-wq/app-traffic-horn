import '../../../core/constants/noise_thresholds.dart';
import '../../../core/services/local_storage.dart';
import '../domain/models/reward_models.dart';
import '../domain/repositories/reward_repository.dart';

/// Local-first reward history and profile repository backed by [LocalDatabase].
/// Only [RecordOrigin.userGenerated] events contribute to the user's profile.
/// One session can produce at most one stored claim: deterministic claim keys
/// make retries idempotent and conflicting duplicate IDs are rejected.
class LocalRewardRepository implements UserDataRewardRepository {
  static const _collection = 'reward_transactions';

  const LocalRewardRepository(this._database);

  final LocalDatabase _database;

  @override
  Future<void> deleteAll() async {
    final rows = await _database.getAll(_collection);
    for (final row in rows) {
      await _database.delete(_collection, row['id'] as String);
    }
  }

  @override
  Future<List<RewardTransaction>> getHistory() async {
    final items = (await _database.getAll(_collection))
        .map(RewardEvent.fromMap)
        .where((event) => event.isUserGenerated)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return items;
  }

  @override
  Future<RewardProfile> getProfile() async {
    final total = (await getHistory()).fold<int>(
      0,
      (sum, tx) => sum + tx.breakdown.totalPoints,
    );
    final tier = total >= RewardConstants.goldTierPoints
        ? 'Gold'
        : total >= RewardConstants.silverTierPoints
            ? 'Silver'
            : 'Bronze';
    return RewardProfile(totalPoints: total, tier: tier);
  }

  /// Finds an existing user-generated claim for [sessionId] by claim key or
  /// legacy session ID, so an old row cannot be bypassed with a new event ID.
  Future<RewardEvent?> findClaimForSession(String sessionId) async {
    final expectedKey = RewardEvent.claimKeyFor(sessionId);
    for (final event in await getHistory()) {
      if (event.claimKey == expectedKey || event.sessionId == sessionId) {
        return event;
      }
    }
    return null;
  }

  @override
  Future<bool> hasClaimForSession(String sessionId) async =>
      await findClaimForSession(sessionId) != null;

  @override
  Future<void> deleteClaimForSession(String sessionId) async {
    final claim = await findClaimForSession(sessionId);
    if (claim == null) return;
    await _database.delete(_collection, claim.id);
  }

  @override
  Future<void> saveTransaction(RewardTransaction tx) async {
    if (!tx.isUserGenerated) {
      throw ArgumentError.value(
        tx.origin,
        'tx.origin',
        'Only user-generated reward events may be stored as real data',
      );
    }
    final existing = await findClaimForSession(tx.sessionId);
    if (existing != null && existing.id != tx.id) {
      throw StateError(
        'Duplicate reward claim for session ${tx.sessionId}: '
        'already claimed by ${existing.id}',
      );
    }
    await _database.put(_collection, tx.id, tx.toMap());
  }
}
