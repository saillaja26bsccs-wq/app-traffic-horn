import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/app_strings.dart';
import 'package:honkless/core/constants/noise_thresholds.dart';
import 'package:honkless/core/models/record_origin.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/rewards/domain/models/reward_calculation.dart';
import 'package:honkless/features/rewards/domain/services/reward_calculation_service.dart';

NoiseSession _session({
  String id = 'session-1',
  double averageDb = 52,
  int hornCount = 0,
  int sampleCount = 300,
  int minutes = 5,
  bool isValid = true,
  RecordOrigin origin = RecordOrigin.userGenerated,
  DateTime? endedAt,
  SessionEndReason endReason = SessionEndReason.userStopped,
}) {
  final start = DateTime.utc(2026, 12, 24, 10, 0);
  return NoiseSession(
    id: id,
    startedAt: start,
    endedAt: endedAt ?? start.add(Duration(minutes: minutes)),
    averageDb: averageDb,
    peakDb: averageDb + 10,
    hornCount: hornCount,
    sampleCount: sampleCount,
    activeDuration: Duration(minutes: minutes),
    isValid: isValid,
    origin: origin,
    endReason: endReason,
  );
}

void main() {
  const service = RewardCalculationService();

  test('eligible quiet session earns all published points with rule explanations',
      () {
    final result = service.calculate(_session(averageDb: 50, hornCount: 0));
    expect(result.canClaim, isTrue);
    expect(result.isEligible, isTrue);
    expect(result.isDuplicate, isFalse);
    expect(result.exclusionReasons, isEmpty);
    expect(result.breakdown.eligible, isTrue);
    expect(result.breakdown.quietDrivingPoints, 20);
    expect(result.breakdown.lowHonkingPoints, 10);
    expect(result.breakdown.improvementBonusPoints, 0);
    expect(result.totalPoints, 30);
    expect(result.claimKey, 'reward:v1:session-1');
    expect(result.rules, hasLength(3));
    expect(result.rules.map((r) => r.met), [true, true, false]);
    expect(result.rules.first.explanation, contains('55 dB rel.'));
    expect(result.uncertaintyNotes, RewardCalculationService.uncertaintyNotes);
    expect(
      result.uncertaintyNotes.join(' '),
      contains('never detects, blames or punishes an individual driver'),
    );
    expect(result.inputs.activeMinutes, 5);
    expect(result.inputs.hornEventsPer10Min, 0);
  });

  test('improvement bonus requires at least 3 dB rel. lower same-phone average',
      () {
    final lower = service.calculate(
      _session(averageDb: 53, hornCount: 20),
      previousSessionAverageDb: 58,
    );
    expect(lower.breakdown.quietDrivingPoints, 20);
    expect(lower.breakdown.lowHonkingPoints, 0);
    expect(lower.breakdown.improvementBonusPoints, 5);
    expect(lower.totalPoints, 25);
    expect(lower.inputs.previousAverageDbRel, 58);
    expect(lower.inputs.hornEventsPer10Min, 40);
    expect(lower.rules.last.explanation, contains('Previous average 58.0'));

    final insufficient = service.calculate(
      _session(averageDb: 54),
      previousSessionAverageDb: 56,
    );
    expect(insufficient.breakdown.improvementBonusPoints, 0);
    expect(insufficient.rules.last.met, isFalse);
  });

  test('excludes demo, incomplete, interrupted, short and low-sample sessions',
      () {
    final cases = <(String, NoiseSession)>[
      ('demo', _session(origin: RecordOrigin.sample)),
      ('incomplete', _session(endedAt: null)),
      ('invalid', _session(isValid: false)),
      (
        'interrupted',
        _session(endReason: SessionEndReason.backgrounded, isValid: true),
      ),
      ('short', _session(minutes: 3)),
      ('low-sample', _session(sampleCount: 59)),
    ];
    for (final (label, session) in cases) {
      final result = service.calculate(session);
      expect(result.canClaim, isFalse, reason: label);
      expect(result.breakdown.eligible, isFalse, reason: label);
      expect(result.totalPoints, 0, reason: label);
      expect(result.exclusionReasons, isNotEmpty, reason: label);
      expect(result.rules.every((r) => !r.met), isTrue, reason: label);
      expect(
        result.rules.every((r) => r.explanation.startsWith('Not scored')),
        isTrue,
        reason: label,
      );
    }
    expect(
      service.calculate(_session(origin: RecordOrigin.demo))
          .exclusionReasons
          .join(' '),
      contains('Illustrative'),
    );
    expect(
      service.calculate(_session(endReason: SessionEndReason.backgrounded, isValid: true))
          .exclusionReasons
          .join(' '),
      contains('Interrupted ending'),
    );
    expect(
      service.calculate(_session(sampleCount: 59)).exclusionReasons.join(' '),
      contains('59'),
    );
  });

  test('duplicate prevention recognizes session IDs and claim keys', () {
    final existing = _session();
    for (final key in <String>[existing.id, 'reward:v1:${existing.id}']) {
      final result = service.calculate(
        existing,
        claimedSessionIds: <String>{key},
      );
      expect(result.isDuplicate, isTrue);
      expect(result.canClaim, isFalse);
      expect(result.totalPoints, 0);
      expect(result.exclusionReasons.join(' '), contains('Duplicate claim'));
    }
  });

  test('published strings make eligibility, uncertainty and dedupe explicit',
      () {
    expect(AppStrings.rewardsNoDriverAttribution, contains('never detects'));
    expect(AppStrings.rewardsEligibility, contains('60 numeric estimates'));
    expect(AppStrings.rewardsDuplicatePrevention, contains('reward:<policy>:'));
    expect(
      RewardConstants.maxRewardPointsPerSession,
      35,
    );
    expect(
      const RewardCalculation(
        sessionId: 's',
        policyVersion: 'v1',
        breakdown: RewardBreakdown(
          eligible: true,
          policyVersion: 'v1',
          quietDrivingPoints: 20,
          lowHonkingPoints: 10,
          improvementBonusPoints: 5,
          totalPoints: 35,
          reason: 'Published v1 rules.',
        ),
        inputs: RewardCalculationInputs(
          activeMinutes: 5,
          averageDbRel: 50,
          hornCount: 0,
          hornEventsPer10Min: 0,
        ),
        rules: [],
        exclusionReasons: [],
        uncertaintyNotes: [],
        claimKey: 'reward:v1:s',
        canClaim: true,
        isDuplicate: false,
      ).totalPoints,
      35,
    );
  });
}
