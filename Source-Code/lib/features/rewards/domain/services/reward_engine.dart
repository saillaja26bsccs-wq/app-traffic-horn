import '../../../../core/constants/noise_thresholds.dart';
import '../../../monitoring/domain/models/noise_session.dart';
import '../models/reward_models.dart';

/// Pure, deterministic, transparent reward rules (v1).
///
/// [evaluate] is the single source of truth for point values. For the full
/// explanation of eligibility, thresholds, uncertainty, exclusions and
/// duplicate protection, use [RewardCalculationService].
class RewardEngine {
  const RewardEngine();

  RewardBreakdown evaluate({
    required NoiseSession session,
    /// Quiet-driving proxy in 0..1 supplied by the caller. The calculation
    /// service uses 1.0 when the average relative level meets the published
    /// quiet threshold and 0.0 otherwise; it never infers per-sample compliance.
    required double quietRatio,
    required double hornEventsPer10Min,
    required bool improvementBonusEligible,
    String? reason,
  }) {
    final minutes = session.activeDuration.inMinutes;
    final interruptionInvalid = !session.isValid;
    if (minutes < RewardConstants.minSessionMinutes ||
        interruptionInvalid ||
        !session.isUserGenerated) {
      return RewardBreakdown(
        eligible: false,
        policyVersion: RewardConstants.policyVersion,
        quietDrivingPoints: 0,
        lowHonkingPoints: 0,
        improvementBonusPoints: 0,
        totalPoints: 0,
        reason: 'Session ineligible: requires >= 5 valid monitored minutes of your own data.',
      );
    }

    final quietPoints = quietRatio >= RewardConstants.quietTimePercentForBonus ? RewardConstants.quietDrivingPoints : 0;
    final lowHornPoints = hornEventsPer10Min <= RewardConstants.maxHornEventsPer10Min ? RewardConstants.lowHonkingPoints : 0;
    final improvement = improvementBonusEligible ? RewardConstants.improvementBonusPoints : 0;
    final total = quietPoints + lowHornPoints + improvement;

    return RewardBreakdown(
      eligible: true,
      policyVersion: RewardConstants.policyVersion,
      quietDrivingPoints: quietPoints,
      lowHonkingPoints: lowHornPoints,
      improvementBonusPoints: improvement,
      totalPoints: total,
      reason: reason ?? 'Calculated using published v1 rules.',
    );
  }
}
