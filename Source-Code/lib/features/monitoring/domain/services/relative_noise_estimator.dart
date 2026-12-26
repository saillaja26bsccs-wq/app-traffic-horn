import 'dart:math' as math;

import '../../../../core/models/model_validation.dart';
import '../../../../core/utils/db_calculator.dart';
import '../models/relative_noise_estimate.dart';

/// Converts short-lived, normalized PCM microphone buffers into approximate
/// **relative** sound-level readings with smoothing and explicit limitations.
///
/// Documented method (see `docs/noise_estimation_method.md`):
/// 1. Native audio capture emits normalized PCM samples in [-1, 1] (PCM / 2^15)
///    in short-lived buffers. No buffer is retained, recorded or written.
/// 2. Non-finite values are ignored; out-of-range values are clamped to [-1, 1].
///    The buffer's root-mean-square (RMS) amplitude is computed:
///    `rms = sqrt(sum(x_i^2) / N)`.
/// 3. RMS is mapped to a relative level index with a fixed, arbitrary display
///    anchor: `L_raw = clamp(20*log10(max(rms, 1e-5)) + 100, 30, 110)`.
///    No SPL calibration, reference tone, microphone sensitivity or AGC
///    compensation is applied; these numbers are NOT calibrated dB SPL.
/// 4. Rapid fluctuations are smoothed with a time-aware exponential moving
///    average: `S_t = alpha * L_raw + (1 - alpha) * S_{t-1}`, where
///    `alpha = 1 - exp(-dt / tau)` and `tau = 2 s`. Frame gaps are clamped so
///    resuming after a pause cannot cause an artificial jump.
/// 5. A heuristic quality indicator and limitations are attached: warm-up,
///    near-noise-floor, clipping and frame-to-frame instability. Confidence is
///    about signal stability, never about calibrated accuracy.
///
/// Pure Dart with no Flutter or plugin imports; fully unit-testable.
class RelativeNoiseEstimator {
  RelativeNoiseEstimator({
    Duration smoothingTau = smoothingTimeConstant,
  })  : _tauMs = smoothingTau.inMilliseconds.toDouble(),
        assert(smoothingTau.inMilliseconds > 0);

  /// EMA time constant: ~63% of a sustained step change is reflected after 2 s.
  static const Duration smoothingTimeConstant = Duration(seconds: 2);

  /// Frame intervals shorter/longer than these are clamped before computing
  /// EMA alpha, protecting against bursty buffers and pauses.
  static const Duration minFrameDelta = Duration(milliseconds: 200);
  static const Duration maxFrameDelta = Duration(seconds: 5);

  /// Minimum buffers before confidence can rise above [MeasurementConfidence.limited].
  static const int minBuffersForModerate = 5;
  static const int minBuffersForGood = 12;

  /// RMS below this (-80 dBFS relative to full scale) nears the typical
  /// microphone noise floor and is flagged as very quiet.
  static const double quietRmsThreshold = 1e-4;

  /// Peak normalized amplitude at/above this suggests clipping or AGC limiting.
  static const double clippingPeakThreshold = 0.98;

  /// EMA of absolute frame-to-frame raw-level deviation, in relative units.
  static const double unstableJitterThreshold = 8.0;
  static const double goodJitterThreshold = 3.0;
  static const double jitterSmoothing = 0.3;

  final double _tauMs;

  int _bufferCount = 0;
  double? _smoothedLevel;
  DateTime? _lastTimestamp;
  DateTime? _lastEmitAt;
  double? _jitter;

  /// Resets smoothing and warm-up state. Call whenever capture stops so the
  /// next session begins with a fresh [MeasurementConfidence.limited] state.
  void reset() {
    _bufferCount = 0;
    _smoothedLevel = null;
    _lastTimestamp = null;
    _lastEmitAt = null;
    _jitter = null;
  }

  /// Processes one short-lived PCM buffer and returns a numeric-only estimate.
  /// Returns `null` when the buffer is empty or contains no finite samples, so
  /// no fabricated reading is emitted for silence/missing data.
  ///
  /// When [emitInterval] is provided, smoothing/jitter/counter state still
  /// advances for **every** buffer, but [RelativeNoiseEstimate] and its
  /// limitation set are allocated only at most once per [emitInterval]. This
  /// keeps the 1 Hz UI cadence without discarding intermediate audio frames.
  RelativeNoiseEstimate? estimate(
    List<double> samples, {
    DateTime? timestamp,
    Duration? emitInterval,
  }) {
    final at = ModelValidation.timestamp(timestamp ?? DateTime.now(), 'timestamp');
    double sumSquares = 0;
    double peak = 0;
    int valid = 0;
    int nearClipping = 0;

    for (final sample in samples) {
      if (!sample.isFinite) continue;
      // Inline clamp avoids num.clamp boxing/allocations on every PCM sample.
      final clamped = sample > 1.0
          ? 1.0
          : sample < -1.0
              ? -1.0
              : sample;
      final magnitude = clamped.abs();
      if (magnitude >= clippingPeakThreshold) nearClipping++;
      if (magnitude > peak) peak = magnitude;
      sumSquares += clamped * clamped;
      valid++;
    }
    if (valid == 0) return null;

    final rms = math.sqrt(sumSquares / valid);
    final rawLevel = DbCalculator.amplitudeToRelativeLevel(rms);

    final previousLevel = _smoothedLevel;
    final previousAt = _lastTimestamp;
    final smoothedLevel = previousLevel != null && previousAt != null
        ? _smoothedStep(
            raw: rawLevel,
            previous: previousLevel,
            timestamp: at,
            previousAt: previousAt,
          )
        : rawLevel;

    final deviation = previousLevel == null ? 0.0 : (rawLevel - previousLevel).abs();
    _jitter = _jitter == null
        ? deviation
        : jitterSmoothing * deviation + (1 - jitterSmoothing) * _jitter!;
    _bufferCount++;
    _smoothedLevel = smoothedLevel;
    _lastTimestamp = at;

    final lastEmit = _lastEmitAt;
    if (emitInterval != null &&
        lastEmit != null &&
        at.difference(lastEmit) < emitInterval) {
      return null;
    }
    _lastEmitAt = at;

    final limitations = <MeasurementLimitation>{
      MeasurementLimitation.noCalibration,
      if (_bufferCount < minBuffersForModerate)
        MeasurementLimitation.fewSamples,
      if (rms < quietRmsThreshold) MeasurementLimitation.veryQuietSignal,
      if (nearClipping > 0) MeasurementLimitation.nearClipping,
      if (_jitter! > unstableJitterThreshold)
        MeasurementLimitation.unstableSignal,
    };

    final confidence = _confidence(limitations);

    return RelativeNoiseEstimate(
      timestamp: at,
      rawLevel: rawLevel,
      smoothedLevel: smoothedLevel,
      rmsAmplitude: rms,
      peakAmplitude: peak,
      samplesUsed: valid,
      bufferCount: _bufferCount,
      confidence: confidence,
      limitations: limitations,
    );
  }

  double _smoothedStep({
    required double raw,
    required double previous,
    required DateTime timestamp,
    required DateTime previousAt,
  }) {
    final rawDelta = timestamp.difference(previousAt).inMilliseconds;
    final clampedDelta = rawDelta < minFrameDelta.inMilliseconds
        ? minFrameDelta.inMilliseconds
        : rawDelta > maxFrameDelta.inMilliseconds
            ? maxFrameDelta.inMilliseconds
            : rawDelta.toDouble();
    final alpha = 1 - math.exp(-clampedDelta / _tauMs);
    return alpha * raw + (1 - alpha) * previous;
  }

  MeasurementConfidence _confidence(Set<MeasurementLimitation> limitations) {
    if (limitations.contains(MeasurementLimitation.fewSamples) ||
        limitations.contains(MeasurementLimitation.nearClipping) ||
        limitations.contains(MeasurementLimitation.unstableSignal)) {
      return MeasurementConfidence.limited;
    }
    if (_bufferCount >= minBuffersForGood &&
        _jitter! <= goodJitterThreshold &&
        !limitations.contains(MeasurementLimitation.veryQuietSignal)) {
      return MeasurementConfidence.good;
    }
    return MeasurementConfidence.moderate;
  }
}
