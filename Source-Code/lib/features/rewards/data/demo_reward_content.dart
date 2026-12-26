import '../../../core/constants/app_strings.dart';
import '../../../core/models/model_validation.dart';
import '../../../core/models/record_origin.dart';
import '../domain/models/reward_badge.dart';
import '../domain/models/reward_models.dart';

/// One illustrative, non-authoritative reward award with its rule explanation.
class DemoRewardAward {
  const DemoRewardAward({
    required this.event,
    required this.explanation,
  });

  final RewardEvent event;
  final String explanation;

  int get points => event.breakdown.totalPoints;

  factory DemoRewardAward.fromMap(Map<String, Object?> map) =>
      DemoRewardAward(
        event: RewardEvent.fromMap(
          ModelValidation.map(map['event'], 'event'),
        ),
        explanation: ModelValidation.nonEmptyString(
          map['explanation'] ?? '',
          'explanation',
        ),
      );

  Map<String, Object?> toMap() => <String, Object?>{
        'event': event.toMap(),
        'explanation': explanation,
      };
}

/// Clearly labelled demonstration rewards, badges and progress.
///
/// Entries are tagged [RecordOrigin.demo] and must never be written to
/// [LocalRewardRepository] or added to a user's real points, badges or history.
/// Every award carries a rule-based explanation and the no-driver-attribution
/// caveat; all values are non-monetary prototypes.
abstract final class DemoRewardContent {
  static const String notice = AppStrings.rewardsDemoNotice;

  static const RewardProfile demoProfile =
      RewardProfile(totalPoints: 85, tier: 'Bronze');

  static List<DemoRewardAward> get demoAwards => <DemoRewardAward>[
        DemoRewardAward(
          event: _demoEvent(
            id: 'demo-award-1',
            sessionId: 'demo-session-1',
            createdAt: DateTime.utc(2026, 1, 1, 10, 7),
            averageDbRel: 50.0,
            hornCount: 0,
            activeMinutes: 7,
            quietPoints: 20,
            lowHornPoints: 10,
            improvementPoints: 0,
            previousAverageDbRel: null,
          ),
          explanation:
              'Demo example: average 50.0 dB rel. ≤ 55 dB rel. earns +20 quiet '
              'average; 0 heuristic horn-like spikes in 7 active minutes '
              '(0.00 per 10 min ≤ 1.0) earns +10; no prior session for '
              'improvement (+0) = 30 non-monetary points. Ambient sound only — '
              'no individual driver is detected or punished.',
        ),
        DemoRewardAward(
          event: _demoEvent(
            id: 'demo-award-2',
            sessionId: 'demo-session-2',
            createdAt: DateTime.utc(2026, 1, 2, 9, 6),
            averageDbRel: 52.0,
            hornCount: 12,
            activeMinutes: 6,
            quietPoints: 20,
            lowHornPoints: 0,
            improvementPoints: 5,
            previousAverageDbRel: 57.0,
          ),
          explanation:
              'Demo example: average 52.0 dB rel. ≤ 55 dB rel. earns +20 quiet '
              'average; 12 heuristic horn-like spikes in 6 active minutes '
              '(20.00 per 10 min > 1.0) earns +0 with no penalty; average '
              'improved by 5.0 dB rel. vs the previous demo session on this '
              'phone earns +5 = 25 non-monetary points. Spike counts describe '
              'surrounding traffic, not a specific driver.',
        ),
        DemoRewardAward(
          event: _demoEvent(
            id: 'demo-award-3',
            sessionId: 'demo-session-3',
            createdAt: DateTime.utc(2026, 1, 3, 18, 8),
            averageDbRel: 54.0,
            hornCount: 0,
            activeMinutes: 8,
            quietPoints: 20,
            lowHornPoints: 10,
            improvementPoints: 0,
            previousAverageDbRel: null,
          ),
          explanation:
              'Demo example: average 54.0 dB rel. ≤ 55 dB rel. earns +20 quiet '
              'average; 0 heuristic horn-like spikes in 8 active minutes '
              '(0.00 per 10 min ≤ 1.0) earns +10; no improvement comparison '
              '(+0) = 30 non-monetary points. Values are uncalibrated dB rel. '
              'estimates from the same phone.',
        ),
      ];

  static RewardProgress get demoProgress => RewardProgress.fromProfile(
        demoProfile,
        earnedSessionCount: demoAwards.length,
        isDemonstration: true,
      );

  static RewardEvent _demoEvent({
    required String id,
    required String sessionId,
    required DateTime createdAt,
    required double averageDbRel,
    required int hornCount,
    required int activeMinutes,
    required int quietPoints,
    required int lowHornPoints,
    required int improvementPoints,
    double? previousAverageDbRel,
  }) {
    final total = quietPoints + lowHornPoints + improvementPoints;
    return RewardEvent(
      id: id,
      sessionId: sessionId,
      createdAt: createdAt,
      claimKey: RewardEvent.claimKeyFor(sessionId),
      origin: RecordOrigin.demo,
      breakdown: RewardBreakdown(
        eligible: true,
        policyVersion: 'v1',
        quietDrivingPoints: quietPoints,
        lowHonkingPoints: lowHornPoints,
        improvementBonusPoints: improvementPoints,
        totalPoints: total,
        reason: 'Demonstration award illustrating published v1 rules.',
      ),
      inputs: RewardCalculationInputs(
        activeMinutes: activeMinutes,
        averageDbRel: averageDbRel,
        hornCount: hornCount,
        hornEventsPer10Min: hornCount * 10.0 / activeMinutes,
        previousAverageDbRel: previousAverageDbRel,
      ),
    );
  }
}
