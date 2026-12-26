import 'dart:math' as math;

/// Pure, documented relative-level math used by the monitoring domain.
/// No Flutter/plugin dependency so this is unit-testable.
///
/// IMPORTANT: these helpers produce an **uncalibrated relative level index**,
/// not calibrated sound pressure level (dB SPL). No reference microphone,
/// 94 dB @ 1 kHz calibration tone, or device-specific gain compensation has
/// been applied. See `docs/noise_estimation_method.md`.
abstract class DbCalculator {
  DbCalculator._();

  /// Smallest RMS amplitude used before taking log10, avoiding log(0).
  static const double minRmsFloor = 1e-5;

  /// Arbitrary display anchor: a full-scale normalized PCM amplitude (1.0)
  /// maps to 100 relative units. This offset is NOT an SPL reference.
  static const double relativeReferenceOffset = 100.0;

  /// Bounds for the relative level index shown in the app.
  static const double minRelativeLevel = 30.0;
  static const double maxRelativeLevel = 110.0;

  /// Converts a normalized RMS amplitude [0.0, 1.0] to an approximate,
  /// relative logarithmic sound-level index:
  ///
  /// `L_rel = clamp(20 * log10(max(amplitude, 1e-5)) + 100, 30, 110)`
  ///
  /// Doubling amplitude adds ~6.0 units; a 10x amplitude increase adds 20
  /// units. Values are comparable only on the same device under similar OS
  /// microphone/AGC settings, and must never be reported as calibrated dB SPL.
  static double amplitudeToRelativeLevel(
    double amplitude, {
    double floor = minRmsFloor,
    double minLevel = minRelativeLevel,
    double maxLevel = maxRelativeLevel,
    double offset = relativeReferenceOffset,
  }) {
    final safe = amplitude.isFinite ? amplitude.clamp(0.0, 1.0) : 0.0;
    final safeFloor = floor > 0 && floor.isFinite ? floor : minRmsFloor;
    final db = 20 * (math.log(math.max(safe, safeFloor)) / math.ln10) + offset;
    return db.clamp(minLevel, maxLevel).toDouble();
  }

  /// Legacy helper retained for existing callers/tests; uses a 1e-4 floor and
  /// [30, 100] clamp. Prefer [amplitudeToRelativeLevel] for new code.
  static double amplitudeToDb(
    double amplitude, {
    double minDb = 30,
    double maxDb = 100,
  }) =>
      amplitudeToRelativeLevel(
        amplitude,
        floor: 1e-4,
        minLevel: minDb,
        maxLevel: maxDb,
      );

  static double average(Iterable<double> values) {
    if (values.isEmpty) return 0;
    return values.reduce((a, b) => a + b) / values.length;
  }
}
