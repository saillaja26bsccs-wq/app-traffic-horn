import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/noise_thresholds.dart';
import 'package:honkless/core/models/model_validation.dart';
import 'package:honkless/core/utils/db_calculator.dart';
import 'package:honkless/features/monitoring/domain/models/noise_reading.dart';
import 'package:honkless/features/monitoring/domain/models/relative_noise_estimate.dart';
import 'package:honkless/features/monitoring/domain/services/relative_noise_estimator.dart';

final _t0 = DateTime.utc(2026, 12, 24, 10, 0, 0);

List<double> _buffer(double amplitude, {int length = 32}) =>
    List<double>.filled(length, amplitude);

double _level(double amplitude) =>
    DbCalculator.amplitudeToRelativeLevel(amplitude);

RelativeNoiseEstimate _feed(
  RelativeNoiseEstimator estimator, {
  required double amplitude,
  required int count,
  Duration step = const Duration(milliseconds: 500),
  DateTime? start,
}) {
  final begin = start ?? _t0;
  late RelativeNoiseEstimate last;
  for (var i = 0; i < count; i++) {
    last = estimator.estimate(
      _buffer(amplitude),
      timestamp: begin.add(step * i),
    )!;
  }
  return last;
}

void main() {
  group('DbCalculator — normal, boundary and invalid inputs', () {
    test('level formula and clamping hold at documented boundaries', () {
      expect(
        DbCalculator.amplitudeToRelativeLevel(DbCalculator.minRmsFloor),
        closeTo(30.0, 1e-9),
      );
      expect(DbCalculator.amplitudeToRelativeLevel(0.0), 30.0);
      expect(DbCalculator.amplitudeToRelativeLevel(-0.5), 30.0);
      expect(DbCalculator.amplitudeToRelativeLevel(0.1), closeTo(80.0, 1e-9));
      expect(DbCalculator.amplitudeToRelativeLevel(1.0), closeTo(100.0, 1e-9));
      expect(DbCalculator.amplitudeToRelativeLevel(2.0), closeTo(100.0, 1e-9));
      expect(DbCalculator.amplitudeToRelativeLevel(double.nan), 30.0);
      expect(DbCalculator.amplitudeToRelativeLevel(double.infinity), 100.0);
      expect(
        DbCalculator.amplitudeToRelativeLevel(-double.infinity),
        30.0,
      );
    });

    test('custom floor, offset and clamp bounds are respected', () {
      expect(
        DbCalculator.amplitudeToRelativeLevel(
          0,
          floor: 1e-4,
          minLevel: 40,
          maxLevel: 90,
          offset: 100,
        ),
        40,
      );
      expect(
        DbCalculator.amplitudeToRelativeLevel(
          1,
          floor: -1,
          minLevel: 40,
          maxLevel: 90,
          offset: 100,
        ),
        90,
      );
    });

    test('average handles empty and finite collections', () {
      expect(DbCalculator.average(const <double>[]), 0);
      expect(DbCalculator.average(const <double>[30, 70]), 50);
    });

    test('NoiseBand boundaries are exact and mismatched bands are rejected', () {
      expect(NoiseBandX.fromDb(54.999), NoiseBand.quiet);
      expect(NoiseBandX.fromDb(55), NoiseBand.moderate);
      expect(NoiseBandX.fromDb(69.999), NoiseBand.moderate);
      expect(NoiseBandX.fromDb(70), NoiseBand.loud);
      expect(NoiseBandX.fromDb(84.999), NoiseBand.loud);
      expect(NoiseBandX.fromDb(85), NoiseBand.veryLoud);

      expect(
        () => EstimatedNoiseReading(
          timestamp: _t0,
          db: 40,
          band: NoiseBand.loud,
        ),
        throwsArgumentError,
      );
      expect(
        EstimatedNoiseReading(
          timestamp: _t0,
          db: 55,
          band: NoiseBand.moderate,
        ).band,
        NoiseBand.moderate,
      );
    });
  });

  group('RelativeNoiseEstimator — normal and boundary inputs', () {
    test('zero, out-of-range, non-finite and empty buffers are handled safely',
        () {
      final estimator = RelativeNoiseEstimator();
      expect(estimator.estimate(const <double>[], timestamp: _t0), isNull);
      expect(
        estimator.estimate(const <double>[double.nan, double.infinity],
            timestamp: _t0),
        isNull,
      );
      expect(
        () => estimator.estimate(
          _buffer(0.1),
          timestamp: DateTime.utc(1999, 1, 1),
        ),
        throwsFormatException,
      );

      final silence = estimator.estimate(_buffer(0.0), timestamp: _t0)!;
      expect(silence.rmsAmplitude, 0);
      expect(silence.rawLevel, 30.0);
      expect(
        silence.limitations.contains(MeasurementLimitation.veryQuietSignal),
        isTrue,
      );

      final clamped = estimator.estimate(
        const <double>[-3.0, 3.0],
        timestamp: _t0.add(const Duration(seconds: 1)),
      )!;
      expect(clamped.samplesUsed, 2);
      expect(clamped.rmsAmplitude, 1.0);
      expect(clamped.rawLevel, 100.0);
      expect(
        clamped.limitations.contains(MeasurementLimitation.nearClipping),
        isTrue,
      );
    });

    test('EMA alpha uses exact min (200 ms) and max (5 s) frame-delta clamps',
        () {
      RelativeNoiseEstimate step(Duration gap) {
        final estimator = RelativeNoiseEstimator();
        estimator.estimate(_buffer(0.01), timestamp: _t0);
        return estimator.estimate(
          _buffer(0.5),
          timestamp: _t0.add(gap),
        )!;
      }

      final minAlpha = 1 - math.exp(-200 / 2000);
      final maxAlpha = 1 - math.exp(-5000 / 2000);
      final quiet = _level(0.01);
      final loud = _level(0.5);

      final shortest = step(Duration.zero);
      final atMin = step(RelativeNoiseEstimator.minFrameDelta);
      expect(shortest.smoothedLevel, closeTo(atMin.smoothedLevel, 1e-9));
      expect(
        shortest.smoothedLevel,
        closeTo(minAlpha * loud + (1 - minAlpha) * quiet, 1e-9),
      );

      final atMax = step(RelativeNoiseEstimator.maxFrameDelta);
      final beyondMax = step(const Duration(hours: 2));
      expect(beyondMax.smoothedLevel, closeTo(atMax.smoothedLevel, 1e-9));
      expect(
        atMax.smoothedLevel,
        closeTo(maxAlpha * loud + (1 - maxAlpha) * quiet, 1e-9),
      );
    });

    test('confidence steps at exact 4/5 and 11/12 buffer boundaries', () {
      final estimator = RelativeNoiseEstimator();
      final fourth = _feed(estimator, amplitude: 0.1, count: 4);
      expect(fourth.confidence, MeasurementConfidence.limited);
      expect(
        fourth.limitations.contains(MeasurementLimitation.fewSamples),
        isTrue,
      );

      final fifth = _feed(
        estimator,
        amplitude: 0.1,
        count: 1,
        start: _t0.add(const Duration(seconds: 2)),
      );
      expect(fifth.confidence, MeasurementConfidence.moderate);
      expect(
        fifth.limitations.contains(MeasurementLimitation.fewSamples),
        isFalse,
      );

      final eleventh = _feed(
        estimator,
        amplitude: 0.1,
        count: 6,
        start: _t0.add(const Duration(seconds: 3)),
      );
      expect(eleventh.confidence, MeasurementConfidence.moderate);

      final twelfth = _feed(
        estimator,
        amplitude: 0.1,
        count: 1,
        start: _t0.add(const Duration(seconds: 9)),
      );
      expect(twelfth.confidence, MeasurementConfidence.good);
      expect(twelfth.bufferCount, 12);
      expect(twelfth.limitations, <MeasurementLimitation>{
        MeasurementLimitation.noCalibration,
      });
    });

    test('quiet and clipping flags use exact amplitude thresholds', () {
      final justQuiet = RelativeNoiseEstimator()
          .estimate(
            _buffer(RelativeNoiseEstimator.quietRmsThreshold - 1e-7),
            timestamp: _t0,
          )!;
      expect(
        justQuiet.limitations.contains(MeasurementLimitation.veryQuietSignal),
        isTrue,
      );

      final atQuietThreshold = RelativeNoiseEstimator()
          .estimate(
            _buffer(RelativeNoiseEstimator.quietRmsThreshold),
            timestamp: _t0,
          )!;
      expect(
        atQuietThreshold.limitations
            .contains(MeasurementLimitation.veryQuietSignal),
        isFalse,
      );

      final belowClip = RelativeNoiseEstimator()
          .estimate(
            _buffer(RelativeNoiseEstimator.clippingPeakThreshold - 0.001),
            timestamp: _t0,
          )!;
      expect(
        belowClip.limitations.contains(MeasurementLimitation.nearClipping),
        isFalse,
      );

      final atClip = RelativeNoiseEstimator()
          .estimate(
            _buffer(RelativeNoiseEstimator.clippingPeakThreshold),
            timestamp: _t0,
          )!;
      expect(
        atClip.limitations.contains(MeasurementLimitation.nearClipping),
        isTrue,
      );
    });

    test('emitInterval boundary emits at exactly 1 s and skips 999 ms', () {
      final estimator = RelativeNoiseEstimator();
      expect(
        estimator.estimate(
          _buffer(0.1),
          timestamp: _t0,
          emitInterval: NoiseThresholds.sampleInterval,
        ),
        isNotNull,
      );
      expect(
        estimator.estimate(
          _buffer(0.1),
          timestamp: _t0.add(const Duration(milliseconds: 999)),
          emitInterval: NoiseThresholds.sampleInterval,
        ),
        isNull,
      );
      final next = estimator.estimate(
        _buffer(0.1),
        timestamp: _t0.add(NoiseThresholds.sampleInterval),
        emitInterval: NoiseThresholds.sampleInterval,
      )!;
      expect(next.bufferCount, 3);
      expect(next.timestamp, _t0.add(NoiseThresholds.sampleInterval));
    });

    test('noCalibration is always present and confidence labels never claim SPL',
        () {
      final estimator = RelativeNoiseEstimator();
      final estimate = _feed(estimator, amplitude: 0.1, count: 12);
      expect(
        estimate.limitations.contains(MeasurementLimitation.noCalibration),
        isTrue,
      );
      expect(MeasurementConfidence.good.label, 'Stable relative reading');
      expect(
        MeasurementConfidence.good.explanation,
        contains('Still uncalibrated'),
      );
    });
  });

  group('RelativeNoiseEstimate — validation boundaries', () {
    RelativeNoiseEstimate build({
      double rawLevel = 60,
      double smoothedLevel = 58,
      double rmsAmplitude = 0.1,
      double peakAmplitude = 0.2,
      int samplesUsed = 32,
      int bufferCount = 1,
      DateTime? timestamp,
      Set<MeasurementLimitation>? limitations,
    }) =>
        RelativeNoiseEstimate(
          timestamp: timestamp ?? _t0,
          rawLevel: rawLevel,
          smoothedLevel: smoothedLevel,
          rmsAmplitude: rmsAmplitude,
          peakAmplitude: peakAmplitude,
          samplesUsed: samplesUsed,
          bufferCount: bufferCount,
          confidence: MeasurementConfidence.moderate,
          limitations: limitations ?? const {MeasurementLimitation.noCalibration},
        );

    test('accepts inclusive numeric bounds and normalizes limitations', () {
      final unordered = <MeasurementLimitation>{
        MeasurementLimitation.noCalibration,
        MeasurementLimitation.nearClipping,
        MeasurementLimitation.fewSamples,
      };
      final estimate = build(
        rawLevel: 0,
        smoothedLevel: ModelValidationMax.db,
        rmsAmplitude: 0,
        peakAmplitude: 1,
        samplesUsed: 1,
        bufferCount: 1,
        limitations: unordered,
      );
      unordered.add(MeasurementLimitation.unstableSignal);
      expect(estimate.limitations.length, 3);
      expect(
        estimate.limitations.toList(),
        [
          MeasurementLimitation.noCalibration,
          MeasurementLimitation.fewSamples,
          MeasurementLimitation.nearClipping,
        ],
      );
      expect(estimate.band, NoiseBand.quiet);
      expect(estimate.toReading().db, estimate.smoothedLevel);
    });

    test('rejects out-of-range numeric fields and invalid timestamps', () {
      for (final buildCase in <RelativeNoiseEstimate Function()>[
        () => build(rawLevel: -1),
        () => build(rawLevel: 141),
        () => build(smoothedLevel: double.nan),
        () => build(rmsAmplitude: -0.01),
        () => build(rmsAmplitude: 1.01),
        () => build(peakAmplitude: double.infinity),
        () => build(samplesUsed: 0),
        () => build(bufferCount: 0),
        () => build(timestamp: DateTime.utc(1999)),
      ]) {
        expect(buildCase, throwsFormatException);
      }
    });
  });
}

abstract final class ModelValidationMax {
  static const double db = 140.0;
}
