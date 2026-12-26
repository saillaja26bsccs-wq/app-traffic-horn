import '../../../../core/models/model_validation.dart';
import 'noise_reading.dart';

/// Signal-quality indicator for a relative level estimate.
///
/// This reflects sample sufficiency and short-term signal stability only. It is
/// NOT a probability of decibel accuracy and does NOT mean the device has been
/// calibrated to a sound pressure level (SPL) reference.
enum MeasurementConfidence { limited, moderate, good }

extension MeasurementConfidenceX on MeasurementConfidence {
  String get label => switch (this) {
        MeasurementConfidence.limited => 'Low confidence',
        MeasurementConfidence.moderate => 'Moderate confidence',
        MeasurementConfidence.good => 'Stable relative reading',
      };

  String get explanation => switch (this) {
        MeasurementConfidence.limited =>
          'Too few samples, unstable signal, or near microphone clipping. '
              'Treat changes cautiously.',
        MeasurementConfidence.moderate =>
          'Enough stable samples for a rough relative comparison on this phone.',
        MeasurementConfidence.good =>
          'Stable relative reading on this phone. Still uncalibrated — compare '
              'trends, not absolute decibels.',
      };
}

/// Why an estimate should be interpreted cautiously.
enum MeasurementLimitation {
  /// No device-specific SPL calibration has ever been performed (always true).
  noCalibration,

  /// Fewer warm-up buffers processed since start/reset.
  fewSamples,

  /// RMS amplitude is close to the assumed device noise floor.
  veryQuietSignal,

  /// One or more PCM samples reached the clipping threshold.
  nearClipping,

  /// Rapid frame-to-frame level variation above the stability threshold.
  unstableSignal,
}

extension MeasurementLimitationX on MeasurementLimitation {
  String get description => switch (this) {
        MeasurementLimitation.noCalibration =>
          'Relative to this phone only — no calibrated or certified dB SPL.',
        MeasurementLimitation.fewSamples =>
          'Warming up: more samples needed before the trend stabilizes.',
        MeasurementLimitation.veryQuietSignal =>
          'Very quiet signal — near the phone microphone noise floor.',
        MeasurementLimitation.nearClipping =>
          'Signal near full scale — the microphone may be clipping or auto-gain limited.',
        MeasurementLimitation.unstableSignal =>
          'Rapid fluctuations — the smoothed reading may lag sudden changes.',
      };
}

/// Result of converting one short-lived PCM buffer into an approximate,
/// relative sound-level reading via [RelativeNoiseEstimator].
///
/// Only numeric values survive conversion; the PCM buffer is discarded by the
/// caller immediately after [RelativeNoiseEstimator.estimate] returns.
class RelativeNoiseEstimate {
  const RelativeNoiseEstimate._({
    required this.timestamp,
    required this.rawLevel,
    required this.smoothedLevel,
    required this.rmsAmplitude,
    required this.peakAmplitude,
    required this.samplesUsed,
    required this.bufferCount,
    required this.confidence,
    required this.limitations,
  });

  factory RelativeNoiseEstimate({
    required DateTime timestamp,
    required double rawLevel,
    required double smoothedLevel,
    required double rmsAmplitude,
    required double peakAmplitude,
    required int samplesUsed,
    required int bufferCount,
    required MeasurementConfidence confidence,
    required Set<MeasurementLimitation> limitations,
  }) {
    return RelativeNoiseEstimate._(
      timestamp: ModelValidation.timestamp(timestamp, 'timestamp'),
      rawLevel: ModelValidation.db(rawLevel, 'rawLevel'),
      smoothedLevel: ModelValidation.db(smoothedLevel, 'smoothedLevel'),
      rmsAmplitude: ModelValidation.finiteDouble(
        rmsAmplitude,
        'rmsAmplitude',
        min: 0,
        max: 1,
      ),
      peakAmplitude: ModelValidation.finiteDouble(
        peakAmplitude,
        'peakAmplitude',
        min: 0,
        max: 1,
      ),
      samplesUsed: ModelValidation.finiteInt(samplesUsed, 'samplesUsed', min: 1),
      bufferCount: ModelValidation.finiteInt(bufferCount, 'bufferCount', min: 1),
      confidence: confidence,
      limitations: Set<MeasurementLimitation>.unmodifiable(
        limitations.toList()
          ..sort((a, b) => a.index.compareTo(b.index)),
      ),
    );
  }

  /// UTC-normalized time of the processed buffer.
  final DateTime timestamp;

  /// Unsmoothed relative level index from this buffer's RMS amplitude.
  final double rawLevel;

  /// Exponentially smoothed relative level index shown to the user.
  final double smoothedLevel;

  /// Root-mean-square of the normalized PCM samples in this buffer [0, 1].
  /// Transient diagnostic only — never persisted.
  final double rmsAmplitude;

  /// Maximum absolute normalized PCM amplitude in this buffer [0, 1].
  /// Transient diagnostic only — never persisted.
  final double peakAmplitude;

  /// Number of finite PCM samples in this buffer.
  final int samplesUsed;

  /// Number of non-empty buffers processed since the last [RelativeNoiseEstimator.reset].
  final int bufferCount;

  /// Heuristic signal-quality indicator; never an accuracy certification.
  final MeasurementConfidence confidence;

  /// Active interpretation caveats, always including [MeasurementLimitation.noCalibration].
  final Set<MeasurementLimitation> limitations;

  /// Relative-band category derived from [smoothedLevel] (not calibrated SPL).
  NoiseBand get band => NoiseBandX.fromDb(smoothedLevel);

  /// Numeric-only reading suitable for local stats and horn heuristics.
  EstimatedNoiseReading toReading() => EstimatedNoiseReading(
        timestamp: timestamp,
        db: smoothedLevel,
      );
}
