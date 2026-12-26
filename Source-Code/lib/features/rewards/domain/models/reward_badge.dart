import '../../../../core/constants/noise_thresholds.dart';
import '../../../../core/models/model_validation.dart';
import 'reward_models.dart';

/// Transparent, non-monetary participation badge with explicit criteria and
/// progress. Badges never imply cash value, legal status or driver scoring.
class RewardBadge {
  const RewardBadge({
    required this.id,
    required this.title,
    required this.description,
    required this.target,
    required this.current,
    required this.unit,
    this.isDemonstration = false,
  })  : assert(target > 0 && current >= 0);

  final String id;
  final String title;
  final String description;
  final int target;
  final int current;
  final String unit;
  final bool isDemonstration;

  bool get unlocked => current >= target;
  int get remaining => unlocked ? 0 : target - current;

  /// 0..1 progress toward [target].
  double get progressFraction =>
      (current / target).clamp(0.0, 1.0).toDouble();

  String get progressLabel =>
      '$current of $target $unit${unlocked ? ' · Unlocked' : ' · $remaining to go'}';
}

/// Tier and badge progress derived from total points and earned session count.
class RewardProgress {
  const RewardProgress({
    required this.currentPoints,
    required this.tier,
    required this.nextTier,
    required this.nextTierTarget,
    required this.badges,
    required this.isDemonstration,
  });

  final int currentPoints;
  final String tier;
  final String? nextTier;
  final int? nextTierTarget;
  final List<RewardBadge> badges;
  final bool isDemonstration;

  int get nextTierRemaining => nextTierTarget == null
      ? 0
      : (nextTierTarget! - currentPoints).clamp(0, nextTierTarget!).toInt();

  /// 0..1 progress toward the next tier, or 1.0 at the highest tier.
  double get tierProgressFraction => nextTierTarget == null
      ? 1.0
      : (currentPoints / nextTierTarget!).clamp(0.0, 1.0).toDouble();

  String? get tierProgressLabel => nextTier == null || nextTierTarget == null
      ? null
      : '$currentPoints of $nextTierTarget points to $nextTier '
          '($nextTierRemaining remaining)';

  factory RewardProgress.fromProfile(
    RewardProfile profile, {
    required int earnedSessionCount,
    bool isDemonstration = false,
  }) {
    final points = ModelValidation.finiteInt(profile.totalPoints, 'totalPoints');
    final sessions = earnedSessionCount < 0 ? 0 : earnedSessionCount;
    final badges = <RewardBadge>[
      RewardBadge(
        id: 'first_quiet_session',
        title: 'First quiet session',
        description:
            'Complete one eligible quiet-driving session (at least 5 active '
            'minutes and 60 numeric estimates).',
        target: 1,
        current: sessions.clamp(0, 1),
        unit: 'earned session',
        isDemonstration: isDemonstration,
      ),
      RewardBadge(
        id: 'calm_regular',
        title: 'Calm regular',
        description:
            'Complete three eligible quiet-driving participation sessions.',
        target: 3,
        current: sessions.clamp(0, 3),
        unit: 'earned sessions',
        isDemonstration: isDemonstration,
      ),
      RewardBadge(
        id: 'silver_tier',
        title: 'Silver progress',
        description:
            'Earn 200 non-monetary participation points under published v1 rules.',
        target: RewardConstants.silverTierPoints,
        current: points.clamp(0, RewardConstants.silverTierPoints),
        unit: 'points',
        isDemonstration: isDemonstration,
      ),
      RewardBadge(
        id: 'gold_tier',
        title: 'Gold progress',
        description:
            'Earn 500 non-monetary participation points under published v1 rules.',
        target: RewardConstants.goldTierPoints,
        current: points.clamp(0, RewardConstants.goldTierPoints),
        unit: 'points',
        isDemonstration: isDemonstration,
      ),
    ];
    final (String? nextTier, int? nextTarget) = points >=
            RewardConstants.goldTierPoints
        ? (null, null)
        : points >= RewardConstants.silverTierPoints
            ? ('Gold', RewardConstants.goldTierPoints)
            : ('Silver', RewardConstants.silverTierPoints);
    return RewardProgress(
      currentPoints: points,
      tier: profile.tier,
      nextTier: nextTier,
      nextTierTarget: nextTarget,
      badges: List<RewardBadge>.unmodifiable(badges),
      isDemonstration: isDemonstration,
    );
  }
}
