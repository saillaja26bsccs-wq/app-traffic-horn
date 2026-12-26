import '../models/reward_models.dart';

abstract class RewardRepository {
  /// Persists one reward event. Implementations must prevent two different
  /// events from claiming the same session ID or claim key.
  Future<void> saveTransaction(RewardTransaction tx);
  Future<List<RewardTransaction>> getHistory();
  Future<RewardProfile> getProfile();
  /// True when a stored user-generated reward event already matches the
  /// session ID or its deterministic claim key.
  Future<bool> hasClaimForSession(String sessionId);
  Future<void> deleteAll();
}

/// Local reward storage supporting removal of a claim when its owning session
/// is deleted by the user, so no reward data outlives a deleted measurement.
abstract class UserDataRewardRepository extends RewardRepository {
  Future<void> deleteClaimForSession(String sessionId);
}
