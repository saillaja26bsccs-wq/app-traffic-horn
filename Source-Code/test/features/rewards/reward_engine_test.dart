import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/rewards/domain/services/reward_engine.dart';

void main() {
  test('ineligible short session returns 0 with reason', () {
    const engine = RewardEngine();
    final session = NoiseSession(
      id: 's1',
      startedAt: DateTime(2026, 1, 1, 10, 0),
      endedAt: DateTime(2026, 1, 1, 10, 2),
      averageDb: 60,
      peakDb: 70,
      hornCount: 0,
      sampleCount: 120,
    );

    final result = engine.evaluate(session: session, quietRatio: 1, hornEventsPer10Min: 0, improvementBonusEligible: false);
    expect(result.eligible, isFalse);
    expect(result.totalPoints, 0);
    expect(result.reason, contains('ineligible'));
  });

  test('eligible quiet low-horn session earns points', () {
    const engine = RewardEngine();
    final session = NoiseSession(
      id: 's2',
      startedAt: DateTime(2026, 1, 1, 10, 0),
      endedAt: DateTime(2026, 1, 1, 10, 10),
      averageDb: 58,
      peakDb: 72,
      hornCount: 1,
      sampleCount: 600,
    );

    final result = engine.evaluate(session: session, quietRatio: 0.8, hornEventsPer10Min: 0.5, improvementBonusEligible: true);
    expect(result.eligible, isTrue);
    expect(result.totalPoints, 35);
    expect(result.policyVersion, 'v1');
  });
}
