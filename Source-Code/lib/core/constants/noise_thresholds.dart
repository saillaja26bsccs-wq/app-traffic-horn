class NoiseThresholds {
  NoiseThresholds._();

  static const double quietMaxDb = 55;
  static const double moderateMaxDb = 70;
  static const double loudMaxDb = 85;
  // > loudMaxDb = very loud

  static const Duration sampleInterval = Duration(seconds: 1);
  /// Android PCM capture rate for the RMS-only estimator. 16 kHz (8 kHz
  /// Nyquist) is sufficient for relative traffic/horn level estimates while
  /// processing ~64% fewer samples per second than the plugin's 44.1 kHz
  /// default. Must be set before `AudioStreamer.audioStream` is accessed.
  static const int pcmSampleRateHz = 16000;
  static const Duration minValidSession = Duration(minutes: 5);
  static const double maxInterruptionRatio = 0.40;
  /// If the microphone stream emits no readings for this long while running,
  /// the session is ended and saved instead of leaving an inactive mic open.
  static const Duration streamStallTimeout = Duration(seconds: 10);
}

/// Published, versioned reward rules. All dB figures are uncalibrated
/// `dB rel.` heuristics on the same phone, never certified SPL or legal limits.
class RewardConstants {
  RewardConstants._();

  static const String policyVersion = 'v1';
  /// Minimum active monitored minutes for a participation reward.
  static const int minSessionMinutes = 5;
  /// Minimum numeric 1 Hz estimates in an eligible session (60 for 5 minutes).
  static const int minNumericSamplesForReward = 60;
  /// Average relative level at or below this uncalibrated index earns the
  /// quiet-average component. A coarse proxy, not per-sample quiet-time proof.
  static const double quietAverageMaxDbRel = 55;
  /// Maximum heuristic horn-like spikes per 10 active minutes for the
  /// low-horn component. Ambient environment only — never driver attribution.
  static const double maxHornEventsPer10Min = 1.0;
  /// Minimum decrease in average dB rel. versus the previous eligible session
  /// on this device required for the improvement bonus.
  static const double improvementMinDbRel = 3.0;
  static const int quietDrivingPoints = 20;
  static const int lowHonkingPoints = 10;
  static const int improvementBonusPoints = 5;
  static const int maxRewardPointsPerSession =
      quietDrivingPoints + lowHonkingPoints + improvementBonusPoints;
  static const int silverTierPoints = 200;
  static const int goldTierPoints = 500;
  /// Legacy v1 engine parameter kept for backwards compatibility with older
  /// callers/tests; the calculation service uses [quietAverageMaxDbRel].
  static const double quietTimePercentForBonus = 0.70;
  /// Minimum numeric samples in one broad area + coarse time bucket.
  static const int minSamplesForHotspot = 20;
  /// Minimum distinct sessions in one broad area + coarse time bucket, so a
  /// single user's session can never be published as a hotspot.
  static const int minSessionsForHotspot = 3;
}

/// Published thresholds for coarse aggregate insights and trend labels.
class InsightConstants {
  InsightConstants._();

  /// Minimum change in aggregate average `dB rel.` between the earliest and
  /// latest qualifying coarse buckets before a trend is called rising/falling.
  static const double trendDeltaDbRel = 3.0;

  /// Minimum number of qualifying coarse time buckets in one broad area before
  /// any trend direction is shown.
  static const int minBucketsForTrend = 2;
}
