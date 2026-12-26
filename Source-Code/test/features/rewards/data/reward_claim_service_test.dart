import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/monitoring/data/local_noise_session_repository.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/rewards/data/local_reward_repository.dart';
import 'package:honkless/features/rewards/domain/models/reward_calculation.dart';
import 'package:honkless/features/rewards/domain/models/reward_models.dart';
import 'package:honkless/features/rewards/domain/repositories/reward_repository.dart';
import 'package:honkless/features/rewards/domain/services/reward_claim_service.dart';

NoiseSession _session({
  required String id,
  DateTime? startedAt,
  double averageDb = 50,
  int hornCount = 0,
  int sampleCount = 300,
  int minutes = 5,
  bool isValid = true,
}) {
  final start = startedAt ?? DateTime.utc(2026, 12, 24, 10, 0);
  return NoiseSession(
    id: id,
    startedAt: start,
    endedAt: start.add(Duration(minutes: minutes)),
    averageDb: averageDb,
    peakDb: averageDb + 10,
    hornCount: hornCount,
    sampleCount: sampleCount,
    activeDuration: Duration(minutes: minutes),
    isValid: isValid,
  );
}

class _FailingRepository implements RewardRepository {
  @override
  Future<void> saveTransaction(RewardTransaction tx) =>
      throw StateError('disk full');

  @override
  Future<List<RewardTransaction>> getHistory() async => const [];

  @override
  Future<RewardProfile> getProfile() async =>
      const RewardProfile(totalPoints: 0, tier: 'Bronze');

  @override
  Future<bool> hasClaimForSession(String sessionId) async => false;

  @override
  Future<void> deleteAll() async {}
}

void main() {
  test('claims once with deterministic key and blocks duplicates', () async {
    final database = InMemoryLocalDatabase();
    await database.initialize();
    final sessions = LocalNoiseSessionRepository(database);
    final rewards = LocalRewardRepository(database);
    final clock = DateTime.utc(2026, 12, 24, 10, 5);
    final service = RewardClaimService(
      rewards,
      sessionRepository: sessions,
      clock: () => clock,
    );
    final session = _session(id: 's1');

    final first = await service.claimSession(session);
    expect(first.outcome, RewardClaimOutcome.claimed);
    expect(first.calculation.claimKey, 'reward:v1:s1');
    expect(first.calculation.totalPoints, 30);
    expect(await rewards.hasClaimForSession('s1'), isTrue);

    final history = await rewards.getHistory();
    expect(history, hasLength(1));
    expect(history.first.id, 'reward:v1:s1');
    expect(history.first.claimKey, 'reward:v1:s1');
    expect(history.first.createdTimestamp.utc, clock);
    expect(history.first.inputs?.averageDbRel, 50);
    expect((await rewards.getProfile()).totalPoints, 30);

    final second = await service.claimSession(session);
    expect(second.outcome, RewardClaimOutcome.duplicate);
    expect(second.calculation.isDuplicate, isTrue);
    expect(await rewards.getHistory(), hasLength(1));
    expect((await rewards.getProfile()).totalPoints, 30);

    // A conflicting duplicate ID for the same session is rejected by storage.
    await expectLater(
      rewards.saveTransaction(
        RewardEvent(
          id: 'different-id',
          sessionId: 's1',
          createdAt: clock,
          breakdown: first.calculation.breakdown,
        ),
      ),
      throwsA(isA<StateError>()),
    );
  });

  test('ineligible session produces no claim or points', () async {
    final database = InMemoryLocalDatabase();
    await database.initialize();
    final rewards = LocalRewardRepository(database);
    final service = RewardClaimService(rewards);

    final result = await service.claimSession(
      _session(id: 's-short', minutes: 2, sampleCount: 10),
    );
    expect(result.outcome, RewardClaimOutcome.ineligible);
    expect(result.calculation.exclusionReasons, isNotEmpty);
    expect(await rewards.getHistory(), isEmpty);
    expect((await rewards.getProfile()).totalPoints, 0);
  });

  test('derives same-phone improvement bonus from earlier eligible session',
      () async {
    final database = InMemoryLocalDatabase();
    await database.initialize();
    final sessions = LocalNoiseSessionRepository(database);
    final rewards = LocalRewardRepository(database);
    final service = RewardClaimService(
      rewards,
      sessionRepository: sessions,
    );
    await sessions.saveSession(
      _session(
        id: 'older',
        startedAt: DateTime.utc(2026, 12, 24, 9, 0),
        averageDb: 60,
      ),
    );

    final result = await service.claimSession(
      _session(id: 'newer', startedAt: DateTime.utc(2026, 12, 24, 10, 0)),
    );
    expect(result.outcome, RewardClaimOutcome.claimed);
    expect(result.calculation.breakdown.improvementBonusPoints, 5);
    expect(result.calculation.totalPoints, 35);
    expect(result.calculation.inputs.previousAverageDbRel, 60);
  });

  test('storage error returns exact message without claiming points', () async {
    final service = RewardClaimService(_FailingRepository());
    final result = await service.claimSession(_session(id: 's-err'));
    expect(result.outcome, RewardClaimOutcome.error);
    expect(result.error, contains('disk full'));
    expect(result.error, contains('Check device storage'));
  });

  test('deleting local data clears the local dedupe ledger', () async {
    final database = InMemoryLocalDatabase();
    await database.initialize();
    final rewards = LocalRewardRepository(database);
    final service = RewardClaimService(rewards);
    final session = _session(id: 's-reset');

    expect((await service.claimSession(session)).outcome,
        RewardClaimOutcome.claimed);
    await rewards.deleteAll();
    expect(await rewards.hasClaimForSession('s-reset'), isFalse);
    expect((await service.claimSession(session)).outcome,
        RewardClaimOutcome.claimed);
  });
}
