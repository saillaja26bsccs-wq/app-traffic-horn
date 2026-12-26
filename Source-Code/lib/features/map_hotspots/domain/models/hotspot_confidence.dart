import '../../../../core/constants/noise_thresholds.dart';

/// Strength of the *aggregate evidence* behind a hotspot area.
///
/// Describes numeric sample and distinct-session coverage only — never acoustic
/// accuracy or calibrated certainty. A single reading can never qualify as
/// evidence that a junction is noisy.
enum HotspotConfidence {
  low,
  moderate,
  high;

  /// Stronger-than-minimum coverage targets used for the "High coverage" tier.
  static const int strongSampleTarget = 100;
  static const int strongSessionTarget = 6;

  String get label => switch (this) {
        HotspotConfidence.low => 'Low coverage',
        HotspotConfidence.moderate => 'Moderate coverage',
        HotspotConfidence.high => 'High coverage',
      };

  String get description => switch (this) {
        HotspotConfidence.low =>
          'Below the minimum evidence thresholds. A single reading or small sample is never proof that a junction is noisy.',
        HotspotConfidence.moderate =>
          'Meets minimum aggregate thresholds; an indication from multiple sessions, not proof that this junction is noisy.',
        HotspotConfidence.high =>
          'Broader aggregate coverage from multiple sessions; still an uncalibrated relative indication, not proof that this junction is noisy.',
      };

  bool get isEvidence =>
      this == HotspotConfidence.moderate || this == HotspotConfidence.high;

  static HotspotConfidence forAggregate({
    required int sampleCount,
    required int sessionCount,
  }) {
    if (sampleCount >= RewardConstants.minSamplesForHotspot &&
        sessionCount >= RewardConstants.minSessionsForHotspot) {
      if (sampleCount >= strongSampleTarget &&
          sessionCount >= strongSessionTarget) {
        return HotspotConfidence.high;
      }
      return HotspotConfidence.moderate;
    }
    return HotspotConfidence.low;
  }
}
