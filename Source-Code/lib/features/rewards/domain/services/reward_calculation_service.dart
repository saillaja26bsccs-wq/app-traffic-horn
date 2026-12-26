import '../../../../core/constants/noise_thresholds.dart';
import '../../../monitoring/domain/models/noise_session.dart';
import '../models/reward_calculation.dart';
import '../models/reward_models.dart';
import 'reward_engine.dart';

/// Pure, deterministic, transparent v1 reward calculation for completed
/// quiet-driving participation sessions.
///
/// Points are participation credits based on numeric on-device estimates and
/// published thresholds. A phone cannot reliably identify which driver caused
/// a horn sound, so horn-like spikes are treated only as ambient environment
/// signals: no individual driver is detected, blamed, scored or punished.
/// Missing a rule simply awards 0 for that component; points are never negative.
class RewardCalculationService {
  const RewardCalculationService({this.engine = const RewardEngine()});

  final RewardEngine engine;

  /// Always shown alongside a calculation so uncertainty is never hidden.
  static const List<String> uncertaintyNotes = <String>[
    'Noise figures are uncalibrated relative indices (dB rel.) estimated on '
        'this phone. No acoustic calibration has been performed; values are '
        'not certified sound-pressure levels.',
    'Horn-like spikes are heuristic acoustic events from the surrounding '
        'sound environment. A phone cannot reliably identify which driver '
        'caused a horn, so HonkLess never detects, blames or punishes an '
        'individual driver.',
    'Nearby vehicles, ambient traffic and phone placement can affect both '
        'level and spike counts. Points reflect participation and the '
        'measured environment, not proof of any one person\'s behaviour.',
    'Points are local, rule-based participation credits with no cash value '
        'in v1.',
  ];

  /// Explains eligibility, evaluates every published rule, lists uncertainty
  /// and exclusions, and returns the deterministic [RewardCalculation.claimKey].
  ///
  /// [claimedSessionIds] may contain stored session IDs or claim keys so the
  /// UI/service can show duplicate prevention before attempting to save.
  /// [previousSessionAverageDb] is an optional earlier average from this same
  /// device, used only for the same-phone improvement bonus.
  RewardCalculation calculate(
    NoiseSession session, {
    Set<String> claimedSessionIds = const <String>{},
    double? previousSessionAverageDb,
  }) {
    final policy = RewardConstants.policyVersion;
    final claimKey = RewardClaimResult.claimKeyFor(session.id, policy);
    final exclusions = <String>[];

    final isDuplicate = claimedSessionIds.contains(session.id) ||
        claimedSessionIds.contains(claimKey);
    if (isDuplicate) {
      exclusions.add(
        'Duplicate claim prevented: session ${session.id} already has a '
        'reward claim under policy $policy.',
      );
    }
    if (!session.isUserGenerated) {
      exclusions.add(
        'Illustrative demo/sample sessions are excluded from rewards.',
      );
    }
    if (session.endedAt == null) {
      exclusions.add('Only completed sessions are eligible.');
    }
    if (session.endReason.isInterruption) {
      exclusions.add(
        'Interrupted ending (${session.endReason.label}) is excluded.',
      );
    }
    if (!session.isValid) {
      exclusions.add(
        'Invalid session: requires at least '
        '${RewardConstants.minSessionMinutes} active minutes and no more than '
        '${(NoiseThresholds.maxInterruptionRatio * 100).round()}% interruption.',
      );
    }
    final activeMinutes = session.activeDuration.inMinutes;
    if (session.activeDuration < NoiseThresholds.minValidSession) {
      exclusions.add(
        'Too short: ${activeMinutes} active minutes, requires at least '
        '${RewardConstants.minSessionMinutes}.',
      );
    }
    if (session.sampleCount < RewardConstants.minNumericSamplesForReward) {
      exclusions.add(
        'Too few numeric estimates: ${session.sampleCount}, requires at '
        'least ${RewardConstants.minNumericSamplesForReward}.',
      );
    }
    if (!session.averageDb.isFinite || !session.peakDb.isFinite) {
      exclusions.add('Invalid numeric session input.');
    }

    final hornEventsPer10Min = activeMinutes > 0
        ? session.hornCount * 10.0 / activeMinutes
        : 0.0;
    final avg = session.averageDb;
    final quietMet =
        avg <= RewardConstants.quietAverageMaxDbRel && exclusions.isEmpty;
    final lowHornMet =
        hornEventsPer10Min <= RewardConstants.maxHornEventsPer10Min &&
            exclusions.isEmpty;
    final improvementMet = previousSessionAverageDb != null &&
        previousSessionAverageDb - avg >=
            RewardConstants.improvementMinDbRel &&
        exclusions.isEmpty;

    final qualified = exclusions.isEmpty;
    final breakdown = qualified
        ? engine.evaluate(
            session: session,
            // Quiet-average proxy: 1.0 when the average relative level meets
            // the published threshold, otherwise 0.0. No per-sample quiet-time
            // fraction is inferred from an average.
            quietRatio: quietMet ? 1.0 : 0.0,
            hornEventsPer10Min: hornEventsPer10Min,
            improvementBonusEligible: improvementMet,
            reason: 'Published $policy rules: '
                'quiet average ${quietMet ? 'met' : 'not met'}, '
                'low horn-like spikes ${lowHornMet ? 'met' : 'not met'}, '
                'improvement ${improvementMet ? 'met' : 'not met'}. '
                'No driver attribution or penalties.',
          )
        : RewardBreakdown(
            eligible: false,
            policyVersion: policy,
            quietDrivingPoints: 0,
            lowHonkingPoints: 0,
            improvementBonusPoints: 0,
            totalPoints: 0,
            reason: exclusions.join(' '),
          );

    final prefix = qualified
        ? ''
        : 'Not scored because the session is ineligible. ';
    final rules = <RewardRuleEvaluation>[
      RewardRuleEvaluation(
        ruleId: 'quiet_average',
        label: 'Quiet average',
        pointsAwarded: breakdown.quietDrivingPoints,
        pointsPossible: RewardConstants.quietDrivingPoints,
        met: quietMet,
        explanation: '$prefix'
            'Average $avg dB rel. vs threshold '
            '≤ ${RewardConstants.quietAverageMaxDbRel} dB rel. on this phone '
            '(average-level proxy, not per-sample proof). '
            '+${RewardConstants.quietDrivingPoints} if met, otherwise 0; '
            'no penalty.',
      ),
      RewardRuleEvaluation(
        ruleId: 'low_horn_spikes',
        label: 'Low horn-like spikes',
        pointsAwarded: breakdown.lowHonkingPoints,
        pointsPossible: RewardConstants.lowHonkingPoints,
        met: lowHornMet,
        explanation: '$prefix'
            '${session.hornCount} heuristic horn-like spike(s) in '
            '$activeMinutes active minutes = '
            '${hornEventsPer10Min.toStringAsFixed(2)} per 10 min vs threshold '
            '≤ ${RewardConstants.maxHornEventsPer10Min} per 10 min. '
            'Counts describe ambient sound only; no driver is identified '
            'or punished. '
            '+${RewardConstants.lowHonkingPoints} if met, otherwise 0.',
      ),
      RewardRuleEvaluation(
        ruleId: 'improvement',
        label: 'Same-phone improvement',
        pointsAwarded: breakdown.improvementBonusPoints,
        pointsPossible: RewardConstants.improvementBonusPoints,
        met: improvementMet,
        explanation: previousSessionAverageDb == null
            ? '$prefix'
                'No previous eligible session on this device for comparison; '
                '+${
                  RewardConstants.improvementBonusPoints
                } only when this phone\'s average improves by at least '
                '${RewardConstants.improvementMinDbRel} dB rel.'
            : '$prefix'
                'Previous average ${previousSessionAverageDb!.toStringAsFixed(1)} '
                'dB rel. vs current ${avg.toStringAsFixed(1)} dB rel.; '
                'requires ≥ ${RewardConstants.improvementMinDbRel} dB rel. '
                'lower on this same phone. '
                '+${RewardConstants.improvementBonusPoints} if met, otherwise 0.',
      ),
    ];

    return RewardCalculation(
      sessionId: session.id,
      policyVersion: policy,
      breakdown: breakdown,
      inputs: RewardCalculationInputs(
        activeMinutes: activeMinutes,
        averageDbRel: avg,
        hornCount: session.hornCount,
        hornEventsPer10Min: hornEventsPer10Min,
        previousAverageDbRel: previousSessionAverageDb,
      ),
      rules: List<RewardRuleEvaluation>.unmodifiable(rules),
      exclusionReasons: List<String>.unmodifiable(exclusions),
      uncertaintyNotes: List<String>.unmodifiable(uncertaintyNotes),
      claimKey: claimKey,
      canClaim: qualified,
      isDuplicate: isDuplicate,
    );
  }
}
