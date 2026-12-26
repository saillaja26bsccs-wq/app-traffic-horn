import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/rewards/data/local_reward_repository.dart';
import 'package:honkless/features/rewards/domain/models/reward_models.dart';

void main() {
  test('persists transactions and derives profile/tier', () async {
    final repo = LocalRewardRepository(InMemoryLocalDatabase());
    final breakdown = RewardBreakdown(
      eligible: true,
      policyVersion: 'v1',
      quietDrivingPoints: 20,
      lowHonkingPoints: 10,
      improvementBonusPoints: 5,
      totalPoints: 35,
      reason: 'Calculated using published v1 rules.',
    );

    await repo.saveTransaction(
      RewardTransaction(
        id: 't1',
        sessionId: 's1',
        createdAt: DateTime(2026, 1, 1, 10, 10),
        breakdown: breakdown,
      ),
    );

    expect(await repo.getHistory(), hasLength(1));
    final profile = await repo.getProfile();
    expect(profile.totalPoints, 35);
    expect(profile.tier, 'Bronze');

    await repo.deleteAll();
    expect(await repo.getHistory(), isEmpty);
    expect((await repo.getProfile()).totalPoints, 0);
  });

  test('prevents duplicate claims for the same session or claim key', () async {
    final repo = LocalRewardRepository(InMemoryLocalDatabase());
    final breakdown = RewardBreakdown(
      eligible: true,
      policyVersion: 'v1',
      quietDrivingPoints: 20,
      lowHonkingPoints: 10,
      improvementBonusPoints: 0,
      totalPoints: 30,
      reason: 'Published v1 rules.',
    );
    final claimKey = RewardEvent.claimKeyFor('s1');
    await repo.saveTransaction(
      RewardTransaction(
        id: claimKey,
        sessionId: 's1',
        createdAt: DateTime(2026, 1, 1, 10, 10),
        breakdown: breakdown,
      ),
    );
    expect(await repo.hasClaimForSession('s1'), isTrue);
    // Idempotent retry with the same deterministic key.
    await repo.saveTransaction(
      RewardTransaction(
        id: claimKey,
        sessionId: 's1',
        createdAt: DateTime(2026, 1, 1, 10, 10),
        breakdown: breakdown,
      ),
    );
    expect(await repo.getHistory(), hasLength(1));
    expect((await repo.getProfile()).totalPoints, 30);
    // Conflicting ID for the same claim key is rejected.
    await expectLater(
      repo.saveTransaction(
        RewardTransaction(
          id: 'other-id',
          sessionId: 's1',
          createdAt: DateTime(2026, 1, 1, 10, 11),
          breakdown: breakdown,
        ),
      ),
      throwsA(isA<StateError>()),
    );
  });
}
