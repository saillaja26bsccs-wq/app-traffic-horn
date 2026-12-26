import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/noise_thresholds.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/monitoring/data/local_noise_session_repository.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/rewards/data/local_reward_repository.dart';
import 'package:honkless/features/rewards/domain/models/reward_models.dart';
import 'package:honkless/features/rewards/domain/services/reward_calculation_service.dart';
import 'package:honkless/features/rewards/domain/services/reward_claim_service.dart';
import 'package:honkless/features/rewards/domain/services/reward_engine.dart';

final _start = DateTime.utc(2026, 12, 24, 10, 0);

NoiseSession _session({
  String id = 'session-1',
  int activeMinutes = 5,
  int wallClockMinutes = 5,
  int sampleCount = 60,
  double averageDb = 50,
  double peakDb = 70,
  int hornCount = 0,
  bool isValid = true,
  RecordOrigin origin = RecordOrigin.userGenerated,
  SessionEndReason endReason = SessionEndReason.userStopped,
  DateTime? startedAt,
}) {
  final start = startedAt ?? _start;
  return NoiseSession(
    id: id,
    startedAt: start,
    endedAt: start.add(Duration(minutes: wallClockMinutes)),
    averageDb: averageDb,
    peakDb: peakDb,
    hornCount: hornCount,
    sampleCount: sampleCount,
    activeDuration: Duration(minutes: activeMinutes),
    isValid: isValid,
    origin: origin,
    endReason: endReason,
  );
}

void main() {
  const calculator = RewardCalculationService();
  const engine = RewardEngine();

  group('RewardEngine — scoring boundaries', () {
    test('minimum 5 active minutes is inclusive; 4:59 is ineligible', () {
      final tooShort = _session(activeMinutes: 4, wallClockMinutes: 4);
      final exact = _session(activeMinutes: 5);
      final eligible = engine.evaluate(
        session: exact,
        quietRatio: 1,
        hornEventsPer10Min: 0,
        improvementBonusEligible: false,
      );
      final ineligible = engine.evaluate(
        session: tooShort,
        quietRatio: 1,
        hornEventsPer10Min: 0,
        improvementBonusEligible: false,
      );

      expect(ineligible.eligible, isFalse);
      expect(ineligible.totalPoints, 0);
      expect(eligible.eligible, isTrue);
      expect(eligible.totalPoints, 30);
    });

    test('quietRatio 0.70 and hornEventsPer10Min 1.0 are inclusive; no penalties',
        () {
      final atBoundary = engine.evaluate(
        session: _session(),
        quietRatio: RewardConstants.quietTimePercentForBonus,
        hornEventsPer10Min: RewardConstants.maxHornEventsPer10Min,
        improvementBonusEligible: true,
      );
      expect(atBoundary.quietDrivingPoints, RewardConstants.quietDrivingPoints);
      expect(atBoundary.lowHonkingPoints, RewardConstants.lowHonkingPoints);
      expect(
        atBoundary.improvementBonusPoints,
        RewardConstants.improvementBonusPoints,
      );
      expect(atBoundary.totalPoints, RewardConstants.maxRewardPointsPerSession);

      final zeroPoints = engine.evaluate(
        session: _session(),
        quietRatio: 0,
        hornEventsPer10Min: 100,
        improvementBonusEligible: false,
      );
      expect(zeroPoints.eligible, isTrue);
      expect(zeroPoints.totalPoints, 0);
      expect(zeroPoints.reason, isNot(contains('penalty')));
    });

    test('invalid or demo sessions are never scored', () {
      for (final session in <NoiseSession>[
        _session(isValid: false),
        _session(origin: RecordOrigin.demo),
        _session(origin: RecordOrigin.sample),
      ]) {
        final result = engine.evaluate(
          session: session,
          quietRatio: 1,
          hornEventsPer10Min: 0,
          improvementBonusEligible: true,
        );
        expect(result.eligible, isFalse);
        expect(result.totalPoints, 0);
      }
    });
  });

  group('RewardCalculationService — eligibility boundaries', () {
    test('exact 5 active minutes and 60 estimates earn 30 points', () {
      final result = calculator.calculate(_session());
      expect(result.isEligible, isTrue);
      expect(result.canClaim, isTrue);
      expect(result.totalPoints, 30);
      expect(result.claimKey, 'reward:v1:session-1');
      expect(result.rules.map((rule) => rule.pointsAwarded), [20, 10, 0]);
    });

    test('59 active seconds or 59 estimates are excluded with reasons', () {
      final short = _session(activeMinutes: 0, wallClockMinutes: 0)
          .copyWith(
        startedAt: _start,
        endedAt: _start.add(const Duration(seconds: 59)),
        activeDuration: const Duration(seconds: 59),
      );
      final shortResult = calculator.calculate(short);
      expect(shortResult.canClaim, isFalse);
      expect(shortResult.exclusionReasons.join(' '), contains('Too short'));

      final lowSamples = calculator.calculate(
        _session(sampleCount: RewardConstants.minNumericSamplesForReward - 1),
      );
      expect(lowSamples.canClaim, isFalse);
      expect(lowSamples.exclusionReasons.join(' '), contains('59'));
    });

    test('quiet average boundary 55.0 is met; 55.01 is not met', () {
      final met = calculator.calculate(
        _session(averageDb: RewardConstants.quietAverageMaxDbRel),
      );
      expect(met.rules.first.met, isTrue);
      expect(met.breakdown.quietDrivingPoints, 20);

      final notMet = calculator.calculate(
        _session(averageDb: RewardConstants.quietAverageMaxDbRel + 0.01),
      );
      expect(notMet.rules.first.met, isFalse);
      expect(notMet.breakdown.quietDrivingPoints, 0);
      expect(notMet.breakdown.lowHonkingPoints, 10);
      expect(notMet.totalPoints, 10);
      expect(notMet.canClaim, isTrue);
    });

    test('horn spike rate boundary 1.0 per 10 min is inclusive', () {
      // 1 horn in 10 active minutes = exactly 1.0 per 10 min.
      final met = calculator.calculate(
        _session(activeMinutes: 10, wallClockMinutes: 10, hornCount: 1),
      );
      expect(met.inputs.hornEventsPer10Min, closeTo(1.0, 1e-9));
      expect(met.rules[1].met, isTrue);
      expect(met.breakdown.lowHonkingPoints, 10);

      // 2 horns in 10 active minutes = 2.0 per 10 min, no negative points.
      final notMet = calculator.calculate(
        _session(activeMinutes: 10, wallClockMinutes: 10, hornCount: 2),
      );
      expect(notMet.rules[1].met, isFalse);
      expect(notMet.breakdown.lowHonkingPoints, 0);
      expect(notMet.totalPoints, 20);
      expect(notMet.canClaim, isTrue);
    });

    test('same-phone improvement boundary is exactly 3.0 dB rel.', () {
      final met = calculator.calculate(
        _session(averageDb: 55),
        previousSessionAverageDb: 58,
      );
      expect(met.breakdown.improvementBonusPoints, 5);
      expect(met.totalPoints, 35);

      final justBelow = calculator.calculate(
        _session(averageDb: 55),
        previousSessionAverageDb: 57.99,
      );
      expect(justBelow.breakdown.improvementBonusPoints, 0);
      expect(justBelow.totalPoints, 30);
    });

    test('every interruption reason and invalid data exclude the session', () {
      for (final reason in SessionEndReason.values.where(
        (r) => r != SessionEndReason.userStopped,
      )) {
        final result = calculator.calculate(_session(endReason: reason));
        expect(result.canClaim, isFalse, reason: reason.name);
        expect(result.totalPoints, 0, reason: reason.name);
        expect(result.exclusionReasons.join(' '), contains('Interrupted ending'));
      }
      final invalid = calculator.calculate(_session(isValid: false));
      expect(invalid.canClaim, isFalse);
      expect(invalid.exclusionReasons.join(' '), contains('Invalid session'));
    });

    test('exactly 40% interruption is valid; marking isValid false excludes', () {
      // 6 active minutes out of 10 wall-clock minutes = 40% interruption.
      final atLimit = _session(activeMinutes: 6, wallClockMinutes: 10);
      final atLimitResult = calculator.calculate(atLimit);
      expect(atLimitResult.canClaim, isTrue);
      expect(atLimitResult.inputs.activeMinutes, 6);

      final markedInvalid = atLimit.copyWith(isValid: false);
      final invalidResult = calculator.calculate(markedInvalid);
      expect(invalidResult.canClaim, isFalse);
      expect(invalidResult.totalPoints, 0);
    });

    test('duplicate claim prevention recognizes session IDs and claim keys', () {
      final session = _session();
      for (final key in <String>[session.id, 'reward:v1:${session.id}']) {
        final result = calculator.calculate(
          session,
          claimedSessionIds: <String>{key},
        );
        expect(result.isDuplicate, isTrue, reason: key);
        expect(result.canClaim, isFalse, reason: key);
        expect(result.totalPoints, 0, reason: key);
        expect(result.exclusionReasons.join(' '), contains('Duplicate claim'));
      }
    });
  });

  group('RewardClaimService — claim ledger boundaries', () {
    test('one eligible session produces exactly one persisted claim', () async {
      final database = InMemoryLocalDatabase();
      final repository = LocalRewardRepository(database);
      final service = RewardClaimService(
        repository,
        clock: () => DateTime.utc(2026, 12, 24, 12),
      );
      final session = _session();

      final first = await service.claimSession(session);
      expect(first.outcome, RewardClaimOutcome.claimed);
      expect(first.calculation.totalPoints, 30);
      expect(await repository.getHistory(), hasLength(1));
      expect(
        await repository.hasClaimForSession(session.id),
        isTrue,
      );

      final second = await service.claimSession(session);
      expect(second.outcome, RewardClaimOutcome.duplicate);
      expect(await repository.getHistory(), hasLength(1));
    });

    test('ineligible session creates no claim and preview matches claim',
        () async {
      final database = InMemoryLocalDatabase();
      final repository = LocalRewardRepository(database);
      final service = RewardClaimService(repository);
      final session = _session(origin: RecordOrigin.demo);

      final preview = await service.preview(session);
      expect(preview.canClaim, isFalse);
      final result = await service.claimSession(session);
      expect(result.outcome, RewardClaimOutcome.ineligible);
      expect(await repository.getHistory(), isEmpty);
    });

    test('same-phone improvement uses only earlier eligible sessions', () async {
      final database = InMemoryLocalDatabase();
      final rewardRepository = LocalRewardRepository(database);
      final sessionRepository = LocalNoiseSessionRepository(database);
      await sessionRepository.saveSession(
        _session(id: 'older', averageDb: 60, startedAt: _start),
      );
      await sessionRepository.saveSession(
        _session(
          id: 'future',
          averageDb: 90,
          startedAt: _start.add(const Duration(hours: 3)),
        ),
      );
      await sessionRepository.saveSession(
        _session(
          id: 'demo-older',
          averageDb: 95,
          startedAt: _start.subtract(const Duration(hours: 1)),
          origin: RecordOrigin.demo,
        ),
      );
      final service = RewardClaimService(
        rewardRepository,
        sessionRepository: sessionRepository,
      );

      final preview = await service.preview(
        _session(id: 'current', averageDb: 55, startedAt: _start.add(const Duration(hours: 2))),
      );
      expect(preview.inputs.previousAverageDbRel, 60);
      expect(preview.breakdown.improvementBonusPoints, 5);
    });
  });
}
