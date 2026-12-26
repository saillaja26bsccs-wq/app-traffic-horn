import '../../../../core/constants/noise_thresholds.dart';
import '../../../../core/models/model_validation.dart';
import '../../../../core/models/record_model.dart';
import '../../../../core/models/record_origin.dart';
import '../../../../core/models/record_timestamp.dart';

enum NoiseBand { quiet, moderate, loud, veryLoud }

extension NoiseBandX on NoiseBand {
  String get label => switch (this) {
        NoiseBand.quiet => 'Quiet',
        NoiseBand.moderate => 'Moderate',
        NoiseBand.loud => 'Loud',
        NoiseBand.veryLoud => 'Very loud',
      };

  static NoiseBand fromDb(double db) {
    if (db < NoiseThresholds.quietMaxDb) return NoiseBand.quiet;
    if (db < NoiseThresholds.moderateMaxDb) return NoiseBand.moderate;
    if (db < NoiseThresholds.loudMaxDb) return NoiseBand.loud;
    return NoiseBand.veryLoud;
  }
}

/// A single estimated noise level derived on-device from microphone amplitude.
///
/// This is an **estimate**, not a calibrated SPL measurement: readings vary by
/// phone and environment. Only numeric values are carried; no audio is stored.
class EstimatedNoiseReading extends RecordModel {
  EstimatedNoiseReading._({
    required this.timestamp,
    required this.db,
    required this.band,
    required this.origin,
  });

  factory EstimatedNoiseReading({
    required DateTime timestamp,
    required double db,
    NoiseBand? band,
    RecordOrigin origin = RecordOrigin.userGenerated,
  }) {
    final validatedDb = ModelValidation.db(db, 'db');
    final derivedBand = NoiseBandX.fromDb(validatedDb);
    if (band != null && band != derivedBand) {
      throw ArgumentError.value(
        band,
        'band',
        'must match the band derived from db ($derivedBand)',
      );
    }
    return EstimatedNoiseReading._(
      timestamp: ModelValidation.timestamp(timestamp, 'timestamp'),
      db: validatedDb,
      band: derivedBand,
      origin: origin,
    );
  }

  factory EstimatedNoiseReading.fromMap(Map<String, Object?> map) =>
      EstimatedNoiseReading(
        timestamp: ModelValidation.timestamp(map['timestamp'], 'timestamp'),
        db: ModelValidation.db(map['db'], 'db'),
        band: map['band'] == null
            ? null
            : ModelValidation.enumValue(
                map['band'],
                'band',
                NoiseBand.values,
              ),
        origin: RecordOrigin.fromMap(map['origin']),
      );

  /// UTC-normalized timestamp of the estimated sample.
  final DateTime timestamp;
  final double db;
  final NoiseBand band;
  @override
  final RecordOrigin origin;

  RecordTimestamp get recordedAt => RecordTimestamp(timestamp);

  @override
  String get id => '${recordedAt.toIso8601String()}_${db.toStringAsFixed(1)}';

  @override
  Map<String, Object?> toMap() => <String, Object?>{
        'timestamp': recordedAt.toIso8601String(),
        'db': db,
        'band': band.name,
        'origin': origin.name,
      };

  EstimatedNoiseReading copyWith({
    DateTime? timestamp,
    double? db,
    NoiseBand? band,
    RecordOrigin? origin,
  }) =>
      EstimatedNoiseReading(
        timestamp: timestamp ?? this.timestamp,
        db: db ?? this.db,
        band: band ?? this.band,
        origin: origin ?? this.origin,
      );
}

/// Backwards-compatible name for [EstimatedNoiseReading].
typedef NoiseReading = EstimatedNoiseReading;
