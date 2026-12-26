import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/utils/db_calculator.dart';
import 'package:honkless/features/monitoring/domain/models/noise_reading.dart';

void main() {
  group('DbCalculator', () {
    test('maps silence-like amplitude to min bound', () {
      expect(DbCalculator.amplitudeToDb(0.00001), greaterThanOrEqualTo(30));
    });

    test('maps max amplitude near max bound', () {
      expect(DbCalculator.amplitudeToDb(1.0), closeTo(100, 0.1));
    });

    test('relative level follows documented 20*log10(rms)+100 formula', () {
      expect(
        DbCalculator.amplitudeToRelativeLevel(1.0),
        closeTo(100.0, 0.001),
      );
      expect(
        DbCalculator.amplitudeToRelativeLevel(0.1),
        closeTo(80.0, 0.001),
      );
      // Doubling RMS adds ~6.02 relative units.
      expect(
        DbCalculator.amplitudeToRelativeLevel(0.2) -
            DbCalculator.amplitudeToRelativeLevel(0.1),
        closeTo(20 * 0.30103, 0.001),
      );
      expect(DbCalculator.amplitudeToRelativeLevel(0.0), 30.0);
      expect(DbCalculator.amplitudeToRelativeLevel(2.0), 100.0);
      expect(DbCalculator.amplitudeToRelativeLevel(double.nan), 30.0);
      expect(DbCalculator.amplitudeToRelativeLevel(double.infinity), 100.0);
    });
  });

  group('NoiseBand', () {
    test('classifies thresholds', () {
      expect(NoiseBandX.fromDb(40), NoiseBand.quiet);
      expect(NoiseBandX.fromDb(60), NoiseBand.moderate);
      expect(NoiseBandX.fromDb(75), NoiseBand.loud);
      expect(NoiseBandX.fromDb(90), NoiseBand.veryLoud);
    });
  });
}
