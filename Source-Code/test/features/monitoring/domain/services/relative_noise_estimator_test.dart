import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/utils/db_calculator.dart';
import 'package:honkless/features/monitoring/domain/models/noise_reading.dart';
import 'package:honkless/features/monitoring/domain/models/relative_noise_estimate.dart';
import 'package:honkless/features/monitoring/domain/services/relative_noise_estimator.dart';

final _t0 = DateTime.utc(2026, 12, 23, 10, 0, 0);

List<double> _buffer(double amplitude, {int length = 64}) =>
    List<double>.filled(length, amplitude);

RelativeNoiseEstimate _feed(
  RelativeNoiseEstimator estimator,
  double amplitude, {
  int count = 1,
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
  group('RelativeNoiseEstimator — documented conversion', () {
    test('returns null for empty or non-finite-only buffers', () {
      final estimator = RelativeNoiseEstimator();
      expect(estimator.estimate(<double>[], timestamp: _t0), isNull);
      expect(
        estimator.estimate(<double>[double.nan, double.infinity, -double.infinity],
            timestamp: _t0),
        isNull,
      );
    });

    test('uses RMS and the documented relative level formula', () {
      final estimator = RelativeNoiseEstimator();
      // RMS of [0.1, -0.1, 0.1, -0.1] is 0.1 -> 20*log10(0.1)+100 = 80.
      final estimate = estimator.estimate(
        const <double>[0.1, -0.1, 0.1, -0.1],
        timestamp: _t0,
      )!;

      expect(estimate.rmsAmplitude, closeTo(0.1, 1e-12));
      expect(estimate.peakAmplitude, closeTo(0.1, 1e-12));
      expect(estimate.rawLevel, closeTo(80.0, 1e-9));
      expect(estimate.smoothedLevel, estimate.rawLevel);
      expect(estimate.samplesUsed, 4);
      expect(estimate.bufferCount, 1);
      expect(estimate.band, NoiseBand.veryLoud);
      expect(estimate.timestamp.isUtc, isTrue);
      expect(estimate.toReading().db, estimate.smoothedLevel);
    });

    test('ignores non-finite samples and clamps out-of-range amplitudes', () {
      final estimator = RelativeNoiseEstimator();
      final estimate = estimator.estimate(
        const <double>[double.nan, 5.0, -5.0, double.infinity, 0.0],
        timestamp: _t0,
      )!;

      expect(estimate.samplesUsed, 3);
      expect(estimate.rmsAmplitude, closeTo(1.0, 1e-12));
      expect(estimate.peakAmplitude, closeTo(1.0, 1e-12));
      expect(estimate.rawLevel, closeTo(DbCalculator.maxRelativeLevel, 1e-9));
      expect(
        estimate.limitations.contains(MeasurementLimitation.nearClipping),
        isTrue,
      );
    });
  });

  group('RelativeNoiseEstimator — smoothing', () {
    test('first estimate has no warm-up bias and is limited', () {
      final estimator = RelativeNoiseEstimator();
      final first = _feed(estimator, 0.01, start: _t0);

      expect(first.smoothedLevel, first.rawLevel);
      expect(first.confidence, MeasurementConfidence.limited);
      expect(
        first.limitations,
        containsAll(<MeasurementLimitation>[
          MeasurementLimitation.noCalibration,
          MeasurementLimitation.fewSamples,
        ]),
      );
    });

    test('EMA dampens rapid fluctuations between quiet and loud buffers', () {
      final estimator = RelativeNoiseEstimator();
      final quiet = DbCalculator.amplitudeToRelativeLevel(0.01);
      final loud = DbCalculator.amplitudeToRelativeLevel(0.5);

      RelativeNoiseEstimate? previous;
      for (var i = 0; i < 8; i++) {
        previous = estimator.estimate(
          _buffer(i.isEven ? 0.01 : 0.5),
          timestamp: _t0.add(Duration(milliseconds: 500 * i)),
        );
      }
      final estimate = previous!;

      expect(estimate.rawLevel, closeTo(loud, 1e-9));
      expect(estimate.smoothedLevel, greaterThan(quiet));
      expect(estimate.smoothedLevel, lessThan(loud));
      final midpoint = (quiet + loud) / 2;
      expect(
        (estimate.smoothedLevel - midpoint).abs(),
        lessThan((estimate.rawLevel - midpoint).abs()),
      );
      expect(
        estimate.limitations.contains(MeasurementLimitation.unstableSignal),
        isTrue,
      );
      expect(estimate.confidence, MeasurementConfidence.limited);
    });

    test('EMA responds more to sustained change with longer frame gaps', () {
      RelativeNoiseEstimate stepAfter(Duration gap) {
        final estimator = RelativeNoiseEstimator();
        estimator.estimate(_buffer(0.01), timestamp: _t0);
        return estimator.estimate(
          _buffer(0.5),
          timestamp: _t0.add(gap),
        )!;
      }

      final shortGap = stepAfter(const Duration(milliseconds: 200));
      final longGap = stepAfter(const Duration(seconds: 5));
      expect(longGap.smoothedLevel, greaterThan(shortGap.smoothedLevel));
    });

    test('clamps very long gaps so pausing cannot cause a huge jump', () {
      final estimator = RelativeNoiseEstimator();
      final first = estimator.estimate(_buffer(0.01), timestamp: _t0)!;
      final maxAllowed = estimator.estimate(
        _buffer(0.5),
        timestamp: _t0.add(const Duration(seconds: 5)),
      )!;
      final afterHour = estimator.estimate(
        _buffer(0.5),
        timestamp: _t0.add(const Duration(hours: 1)),
      )!;

      expect(afterHour.smoothedLevel, closeTo(maxAllowed.smoothedLevel, 1e-9));
      expect(afterHour.smoothedLevel, greaterThan(first.smoothedLevel));
      expect(
        afterHour.smoothedLevel,
        lessThan(DbCalculator.amplitudeToRelativeLevel(0.5)),
      );
    });

    test('reset clears smoothing and warm-up state', () {
      final estimator = RelativeNoiseEstimator();
      _feed(estimator, 0.5, count: 12);
      estimator.reset();

      final first = _feed(estimator, 0.01, start: _t0.add(const Duration(hours: 2)));
      expect(first.bufferCount, 1);
      expect(first.smoothedLevel, first.rawLevel);
      expect(first.confidence, MeasurementConfidence.limited);
      expect(
        first.limitations.contains(MeasurementLimitation.fewSamples),
        isTrue,
      );
    });
  });

  group('RelativeNoiseEstimator — confidence and limitations', () {
    test('steady signal progresses to good confidence with only noCalibration',
        () {
      final estimator = RelativeNoiseEstimator();
      final moderate = _feed(estimator, 0.1, count: 5);
      final good = _feed(
        estimator,
        0.1,
        count: 7,
        start: _t0.add(const Duration(seconds: 3)),
      );

      expect(moderate.confidence, MeasurementConfidence.moderate);
      expect(good.confidence, MeasurementConfidence.good);
      expect(good.limitations, <MeasurementLimitation>{
        MeasurementLimitation.noCalibration,
      });
      expect(good.bufferCount, 12);
    });

    test('very quiet signal is flagged and never reaches good confidence', () {
      final estimator = RelativeNoiseEstimator();
      final estimate = _feed(estimator, 1e-5, count: 20);

      expect(
        estimate.limitations.contains(MeasurementLimitation.veryQuietSignal),
        isTrue,
      );
      expect(
        estimate.limitations.contains(MeasurementLimitation.noCalibration),
        isTrue,
      );
      expect(estimate.confidence, isNot(MeasurementConfidence.good));
    });

    test('near-clipping signal is flagged and stays limited', () {
      final estimator = RelativeNoiseEstimator();
      final estimate = _feed(estimator, 0.1, count: 20);

      final clipped = estimator.estimate(
        _buffer(-0.99),
        timestamp: estimate.timestamp.add(const Duration(milliseconds: 500)),
      )!;

      expect(
        clipped.limitations.contains(MeasurementLimitation.nearClipping),
        isTrue,
      );
      expect(clipped.confidence, MeasurementConfidence.limited);
    });

    test('noCalibration is always present and descriptions avoid SPL claims',
        () {
      final estimator = RelativeNoiseEstimator();
      for (final amplitude in <double>[0.0, 0.01, 0.1, 0.5, 1.0]) {
        final estimate = estimator.estimate(
          _buffer(amplitude),
          timestamp: _t0.add(Duration(seconds: amplitude == 0.0 ? 0 : 1)),
        )!;
        expect(
          estimate.limitations.contains(MeasurementLimitation.noCalibration),
          isTrue,
        );
      }
      expect(
        MeasurementLimitation.noCalibration.description,
        contains('no calibrated or certified dB SPL'),
      );
    });
  });

  group('RelativeNoiseEstimator — emission throttling', () {
    test('advances every PCM buffer but allocates estimates at emitInterval',
        () {
      final estimator = RelativeNoiseEstimator();
      final emitted = <RelativeNoiseEstimate>[];
      // 100 x 10 ms frames (~16 kHz buffer cadence) = 1 second of audio.
      for (var i = 0; i < 100; i++) {
        final estimate = estimator.estimate(
          _buffer(0.1),
          timestamp: _t0.add(Duration(milliseconds: 10 * i)),
          emitInterval: const Duration(seconds: 1),
        );
        if (estimate != null) emitted.add(estimate);
      }

      expect(emitted, hasLength(2));
      expect(emitted.first.bufferCount, 1);
      expect(emitted.last.bufferCount, 100);
      expect(emitted.last.timestamp, _t0.add(const Duration(seconds: 1)));
    });

    test('reset lets the next session emit immediately', () {
      final estimator = RelativeNoiseEstimator();
      expect(
        estimator.estimate(
          _buffer(0.1),
          timestamp: _t0,
          emitInterval: const Duration(seconds: 1),
        ),
        isNotNull,
      );
      expect(
        estimator.estimate(
          _buffer(0.1),
          timestamp: _t0.add(const Duration(milliseconds: 100)),
          emitInterval: const Duration(seconds: 1),
        ),
        isNull,
      );
      estimator.reset();
      expect(
        estimator.estimate(
          _buffer(0.1),
          timestamp: _t0.add(const Duration(milliseconds: 200)),
          emitInterval: const Duration(seconds: 1),
        ),
        isNotNull,
      );
    });
  });

  group('RelativeNoiseEstimate — validation', () {
    test('rejects invalid numeric fields and returns immutable limitations', () {
      final limitations = <MeasurementLimitation>{
        MeasurementLimitation.noCalibration,
      };
      final estimate = RelativeNoiseEstimate(
        timestamp: _t0,
        rawLevel: 60,
        smoothedLevel: 58,
        rmsAmplitude: 0.1,
        peakAmplitude: 0.2,
        samplesUsed: 64,
        bufferCount: 3,
        confidence: MeasurementConfidence.moderate,
        limitations: limitations,
      );
      limitations.add(MeasurementLimitation.nearClipping);
      expect(estimate.limitations, hasLength(1));

      expect(
        () => RelativeNoiseEstimate(
          timestamp: _t0,
          rawLevel: 200,
          smoothedLevel: 58,
          rmsAmplitude: 0.1,
          peakAmplitude: 0.2,
          samplesUsed: 64,
          bufferCount: 3,
          confidence: MeasurementConfidence.moderate,
          limitations: const {MeasurementLimitation.noCalibration},
        ),
        throwsFormatException,
      );
      expect(
        () => RelativeNoiseEstimate(
          timestamp: _t0,
          rawLevel: 60,
          smoothedLevel: 58,
          rmsAmplitude: 1.5,
          peakAmplitude: 0.2,
          samplesUsed: 64,
          bufferCount: 3,
          confidence: MeasurementConfidence.moderate,
          limitations: const {MeasurementLimitation.noCalibration},
        ),
        throwsFormatException,
      );
    });
  });
}
