import '../../../../core/constants/noise_thresholds.dart';
import '../../../../core/models/model_validation.dart';
import '../../../../core/models/record_model.dart';
import '../../../../core/models/record_origin.dart';
import '../../../../core/models/record_timestamp.dart';

/// Numeric inputs used by the transparent calculation, stored with the claim
/// so the points can always be reproduced and audited on-device.
class RewardCalculationInputs {
  const RewardCalculationInputs({
    required this.activeMinutes,
    required this.averageDbRel,
    required this.hornCount,
    required this.hornEventsPer10Min,
    this.previousAverageDbRel,
  });

  final int activeMinutes;
  final double averageDbRel;
  final int hornCount;
  final double hornEventsPer10Min;
  final double? previousAverageDbRel;

  Map<String, Object?> toMap() => <String, Object?>{
        'activeMinutes': activeMinutes,
        'averageDbRel': averageDbRel,
        'hornCount': hornCount,
        'hornEventsPer10Min': hornEventsPer10Min,
        'previousAverageDbRel': previousAverageDbRel,
      };

  factory RewardCalculationInputs.fromMap(Map<String, Object?> map) =>
      RewardCalculationInputs(
        activeMinutes: ModelValidation.finiteInt(
          map['activeMinutes'],
          'activeMinutes',
        ),
        averageDbRel: ModelValidation.finiteDouble(
          map['averageDbRel'],
          'averageDbRel',
        ),
        hornCount: ModelValidation.finiteInt(map['hornCount'], 'hornCount'),
        hornEventsPer10Min: ModelValidation.finiteDouble(
          map['hornEventsPer10Min'],
          'hornEventsPer10Min',
          min: 0,
        ),
        previousAverageDbRel: map['previousAverageDbRel'] == null
            ? null
            : ModelValidation.finiteDouble(
                map['previousAverageDbRel'],
                'previousAverageDbRel',
              ),
      );
}

/// Transparent, versioned breakdown of points awarded (or withheld) for a session.
class RewardBreakdown {
  factory RewardBreakdown({
    required bool eligible,
    required String policyVersion,
    required int quietDrivingPoints,
    required int lowHonkingPoints,
    required int improvementBonusPoints,
    required int totalPoints,
    required String reason,
  }) {
    final quiet = ModelValidation.finiteInt(
      quietDrivingPoints,
      'quietDrivingPoints',
    );
    final low = ModelValidation.finiteInt(lowHonkingPoints, 'lowHonkingPoints');
    final improvement = ModelValidation.finiteInt(
      improvementBonusPoints,
      'improvementBonusPoints',
    );
    final total = ModelValidation.finiteInt(totalPoints, 'totalPoints');
    ModelValidation.check(
      total == quiet + low + improvement,
      'totalPoints must equal the sum of the component points',
      code: 'totalPoints',
    );
    return RewardBreakdown._(
      eligible: ModelValidation.boolean(eligible, 'eligible'),
      policyVersion: ModelValidation.nonEmptyString(
        policyVersion,
        'policyVersion',
      ),
      quietDrivingPoints: quiet,
      lowHonkingPoints: low,
      improvementBonusPoints: improvement,
      totalPoints: total,
      reason: ModelValidation.nonEmptyString(reason, 'reason'),
    );
  }

  factory RewardBreakdown.fromMap(Map<String, Object?> map) => RewardBreakdown(
        eligible: ModelValidation.boolean(
          map['eligible'],
          'eligible',
          fallback: false,
        ),
        policyVersion: ModelValidation.nonEmptyString(
          map['policyVersion'] ?? 'v1',
          'policyVersion',
        ),
        quietDrivingPoints: (map['quietDrivingPoints'] as num?)?.toInt() ?? 0,
        lowHonkingPoints: (map['lowHonkingPoints'] as num?)?.toInt() ?? 0,
        improvementBonusPoints:
            (map['improvementBonusPoints'] as num?)?.toInt() ?? 0,
        totalPoints: (map['totalPoints'] as num?)?.toInt() ?? 0,
        reason: ModelValidation.nonEmptyString(
          map['reason'] ?? 'Calculated from published rules.',
          'reason',
        ),
      );

  RewardBreakdown._({
    required this.eligible,
    required this.policyVersion,
    required this.quietDrivingPoints,
    required this.lowHonkingPoints,
    required this.improvementBonusPoints,
    required this.totalPoints,
    required this.reason,
  });

  final bool eligible;
  final String policyVersion;
  final int quietDrivingPoints;
  final int lowHonkingPoints;
  final int improvementBonusPoints;
  final int totalPoints;
  final String reason;

  Map<String, Object?> toMap() => <String, Object?>{
        'eligible': eligible,
        'policyVersion': policyVersion,
        'quietDrivingPoints': quietDrivingPoints,
        'lowHonkingPoints': lowHonkingPoints,
        'improvementBonusPoints': improvementBonusPoints,
        'totalPoints': totalPoints,
        'reason': reason,
      };
}

/// A reward event produced from a real user session.
///
/// Illustrative or seeded reward events must carry [RecordOrigin.demo] or
/// [RecordOrigin.sample] and are excluded from profile totals by the repository.
class RewardEvent extends RecordModel {
  RewardEvent._({
    required this.id,
    required this.sessionId,
    required this.createdAt,
    required this.breakdown,
    required this.claimKey,
    required this.inputs,
    required this.origin,
  });

  /// Deterministic key for one session under one policy version.
  static String claimKeyFor(String sessionId, [String? policyVersion]) =>
      'reward:${policyVersion ?? RewardConstants.policyVersion}:$sessionId';

  factory RewardEvent({
    required String id,
    required String sessionId,
    required DateTime createdAt,
    required RewardBreakdown breakdown,
    String? claimKey,
    RewardCalculationInputs? inputs,
    RecordOrigin origin = RecordOrigin.userGenerated,
  }) =>
      RewardEvent._(
        id: ModelValidation.nonEmptyString(id, 'id'),
        sessionId: ModelValidation.nonEmptyString(sessionId, 'sessionId'),
        createdAt: ModelValidation.timestamp(createdAt, 'createdAt'),
        breakdown: breakdown,
        claimKey: ModelValidation.nonEmptyString(
          claimKey ??
              RewardEvent.claimKeyFor(
                sessionId,
                breakdown.policyVersion,
              ),
          'claimKey',
        ),
        inputs: inputs,
        origin: origin,
      );

  factory RewardEvent.fromMap(Map<String, Object?> map) {
    final breakdown = RewardBreakdown.fromMap(
      ModelValidation.map(map['breakdown'], 'breakdown'),
    );
    final sessionId =
        ModelValidation.nonEmptyString(map['sessionId'], 'sessionId');
    final rawInputs = map['inputs'];
    return RewardEvent(
      id: ModelValidation.nonEmptyString(map['id'], 'id'),
      sessionId: sessionId,
      createdAt: ModelValidation.timestamp(map['createdAt'], 'createdAt'),
      breakdown: breakdown,
      claimKey: map['claimKey'] as String? ??
          RewardEvent.claimKeyFor(sessionId, breakdown.policyVersion),
      inputs: rawInputs == null
          ? null
          : RewardCalculationInputs.fromMap(
              ModelValidation.map(rawInputs, 'inputs'),
            ),
      origin: RecordOrigin.fromMap(map['origin']),
    );
  }

  @override
  final String id;
  final String sessionId;
  final DateTime createdAt;
  final RewardBreakdown breakdown;

  /// Stable deduplication key (`reward:<policyVersion>:<sessionId>`).
  final String claimKey;
  final RewardCalculationInputs? inputs;
  @override
  final RecordOrigin origin;

  RecordTimestamp get createdTimestamp => RecordTimestamp(createdAt);

  @override
  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'sessionId': sessionId,
        'createdAt': createdTimestamp.toIso8601String(),
        'breakdown': breakdown.toMap(),
        'claimKey': claimKey,
        'inputs': inputs?.toMap(),
        'origin': origin.name,
      };
}

/// Backwards-compatible name for [RewardEvent].
typedef RewardTransaction = RewardEvent;

/// Aggregate points and tier derived from real user-generated reward events.
class RewardProfile {
  const RewardProfile({
    required this.totalPoints,
    required this.tier,
  });

  factory RewardProfile.fromMap(Map<String, Object?> map) => RewardProfile(
        totalPoints: ModelValidation.finiteInt(map['totalPoints'], 'totalPoints'),
        tier: ModelValidation.nonEmptyString(
          map['tier'] ?? 'Bronze',
          'tier',
        ),
      );

  final int totalPoints;
  final String tier;

  Map<String, Object?> toMap() => <String, Object?>{
        'totalPoints': totalPoints,
        'tier': tier,
      };
}
