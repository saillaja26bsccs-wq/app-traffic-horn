import '../../../../core/constants/noise_thresholds.dart';
import '../../../../core/models/model_validation.dart';
import 'reward_models.dart';

export 'reward_models.dart';

/// Result of attempting to claim a reward for one completed session.
enum RewardClaimOutcome { claimed, ineligible, duplicate, error }

/// One published rule and how it applied to a specific session.
class RewardRuleEvaluation {
  const RewardRuleEvaluation({
    required this.ruleId,
    required this.label,
    required this.pointsAwarded,
    required this.pointsPossible,
    required this.met,
    required this.explanation,
  }) : assert(pointsAwarded >= 0 && pointsAwarded <= pointsPossible);

  final String ruleId;
  final String label;
  final int pointsAwarded;
  final int pointsPossible;
  final bool met;
  final String explanation;

  Map<String, Object?> toMap() => <String, Object?>{
        'ruleId': ruleId,
        'label': label,
        'pointsAwarded': pointsAwarded,
        'pointsPossible': pointsPossible,
        'met': met,
        'explanation': explanation,
      };

  factory RewardRuleEvaluation.fromMap(Map<String, Object?> map) =>
      RewardRuleEvaluation(
        ruleId: ModelValidation.nonEmptyString(map['ruleId'], 'ruleId'),
        label: ModelValidation.nonEmptyString(map['label'], 'label'),
        pointsAwarded: ModelValidation.finiteInt(
          map['pointsAwarded'],
          'pointsAwarded',
        ),
        pointsPossible: ModelValidation.finiteInt(
          map['pointsPossible'],
          'pointsPossible',
        ),
        met: ModelValidation.boolean(map['met'], 'met', fallback: false),
        explanation: ModelValidation.nonEmptyString(
          map['explanation'] ?? '',
          'explanation',
        ),
      );
}

/// Complete, reproducible reward calculation for a single session.
///
/// Explains eligibility, each rule's threshold and outcome, uncertainty,
/// exclusions and the deterministic [claimKey] used to prevent duplicate
/// claims. Never asserts that a particular driver caused a horn.
class RewardCalculation {
  const RewardCalculation({
    required this.sessionId,
    required this.policyVersion,
    required this.breakdown,
    required this.inputs,
    required this.rules,
    required this.exclusionReasons,
    required this.uncertaintyNotes,
    required this.claimKey,
    required this.canClaim,
    required this.isDuplicate,
  });

  final String sessionId;
  final String policyVersion;
  final RewardBreakdown breakdown;
  final RewardCalculationInputs inputs;
  final List<RewardRuleEvaluation> rules;
  final List<String> exclusionReasons;
  final List<String> uncertaintyNotes;

  /// Deterministic key derived from policy version and session ID; used as the
  /// stored reward event ID so one session cannot produce two claims.
  final String claimKey;
  final bool canClaim;
  final bool isDuplicate;

  int get totalPoints => breakdown.totalPoints;
  bool get isEligible => breakdown.eligible && !isDuplicate;

  Map<String, Object?> toMap() => <String, Object?>{
        'sessionId': sessionId,
        'policyVersion': policyVersion,
        'breakdown': breakdown.toMap(),
        'inputs': inputs.toMap(),
        'rules': [for (final rule in rules) rule.toMap()],
        'exclusionReasons': exclusionReasons,
        'uncertaintyNotes': uncertaintyNotes,
        'claimKey': claimKey,
        'canClaim': canClaim,
        'isDuplicate': isDuplicate,
      };
}

/// Outcome of attempting to persist one claim, including its calculation and
/// an exact error message when local storage fails.
class RewardClaimResult {
  const RewardClaimResult({
    required this.outcome,
    required this.calculation,
    this.error,
  });

  final RewardClaimOutcome outcome;
  final RewardCalculation calculation;
  final String? error;

  bool get claimed => outcome == RewardClaimOutcome.claimed;

  /// Deterministic claim key for one session under one published policy.
  static String claimKeyFor(String sessionId, [String? policyVersion]) =>
      RewardEvent.claimKeyFor(sessionId, policyVersion);
}
