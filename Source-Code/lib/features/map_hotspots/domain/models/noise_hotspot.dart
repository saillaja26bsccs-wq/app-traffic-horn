import '../../../../core/constants/noise_thresholds.dart';
import '../../../../core/models/model_validation.dart';
import '../../../../core/models/record_model.dart';
import '../../../../core/models/record_origin.dart';
import '../../../../core/models/record_timestamp.dart';
import '../../../../core/utils/geo_cell_utils.dart';
import 'hotspot_confidence.dart';
import 'time_window.dart';

/// Aggregated noisy-junction indication for a broad map area and coarse time
/// bucket. Contains only aggregate counts and the rounded area center — never
/// session IDs, precise coordinates, continuous routes or travel histories.
///
/// [sessionCount] is the number of distinct sessions contributing to the
/// aggregate. A single reading/session is never presented as proof that a
/// junction is noisy: [hasSufficientData] requires both
/// [RewardConstants.minSamplesForHotspot] samples and
/// [RewardConstants.minSessionsForHotspot] sessions.
///
/// [origin] distinguishes aggregates derived from real user sessions
/// ([RecordOrigin.userGenerated]) from illustrative records
/// ([RecordOrigin.demo] / [RecordOrigin.sample]).
class NoiseHotspot extends RecordModel {
  NoiseHotspot._({
    required this.areaCellId,
    required this.latitude,
    required this.longitude,
    required this.averageDb,
    required this.sampleCount,
    required this.sessionCount,
    required this.hornEvents,
    required this.window,
    required this.windowStart,
    required this.windowEnd,
    required this.updatedAt,
    required this.origin,
  });

  factory NoiseHotspot({
    required String areaCellId,
    required double latitude,
    required double longitude,
    required double averageDb,
    required int sampleCount,
    required int sessionCount,
    required int hornEvents,
    required DateTime windowStart,
    required DateTime windowEnd,
    required DateTime updatedAt,
    TimeWindow window = TimeWindow.last24Hours,
    RecordOrigin origin = RecordOrigin.userGenerated,
  }) {
    final cellId = ModelValidation.nonEmptyString(
      areaCellId,
      'areaCellId',
    );
    ModelValidation.check(
      GeoCellUtils.isCoarseCellId(cellId),
      'areaCellId must be a broad two-decimal area cell ID',
      code: 'areaCellId',
    );
    final center = GeoCellUtils.centerForCellId(cellId)!;
    ModelValidation.check(
      latitude == center.lat && longitude == center.lng,
      'latitude/longitude must equal the broad area cell center',
      code: 'latitude',
    );
    final start = ModelValidation.timestamp(windowStart, 'windowStart');
    final end = ModelValidation.timestamp(windowEnd, 'windowEnd');
    ModelValidation.check(
      !end.isBefore(start),
      'windowEnd must not precede windowStart',
      code: 'windowEnd',
    );
    final samples = ModelValidation.finiteInt(sampleCount, 'sampleCount');
    final sessions = ModelValidation.finiteInt(sessionCount, 'sessionCount');
    ModelValidation.check(
      samples >= 1 && sessions >= 1,
      'aggregate requires at least one sample and one session',
      code: 'sampleCount',
    );
    ModelValidation.check(
      sessions <= samples,
      'sessionCount cannot exceed sampleCount',
      code: 'sessionCount',
    );
    return NoiseHotspot._(
      areaCellId: cellId,
      latitude: ModelValidation.latitude(latitude, 'latitude'),
      longitude: ModelValidation.longitude(longitude, 'longitude'),
      averageDb: ModelValidation.db(averageDb, 'averageDb'),
      sampleCount: samples,
      sessionCount: sessions,
      hornEvents: ModelValidation.finiteInt(hornEvents, 'hornEvents'),
      window: window,
      windowStart: start,
      windowEnd: end,
      updatedAt: ModelValidation.timestamp(updatedAt, 'updatedAt'),
      origin: origin,
    );
  }

  factory NoiseHotspot.fromMap(Map<String, Object?> map) => NoiseHotspot(
        areaCellId: ModelValidation.nonEmptyString(
          map['areaCellId'],
          'areaCellId',
        ),
        latitude: ModelValidation.latitude(map['latitude'], 'latitude'),
        longitude: ModelValidation.longitude(map['longitude'], 'longitude'),
        averageDb: ModelValidation.db(map['averageDb'], 'averageDb'),
        sampleCount: ModelValidation.finiteInt(map['sampleCount'], 'sampleCount'),
        sessionCount: ModelValidation.finiteInt(
          map['sessionCount'] ?? 1,
          'sessionCount',
        ),
        hornEvents: ModelValidation.finiteInt(map['hornEvents'], 'hornEvents'),
        window: ModelValidation.enumValue(
          map['window'],
          'window',
          TimeWindow.values,
          fallback: TimeWindow.last24Hours,
        ),
        windowStart: ModelValidation.timestamp(
          map['windowStart'],
          'windowStart',
        ),
        windowEnd: ModelValidation.timestamp(map['windowEnd'], 'windowEnd'),
        updatedAt: ModelValidation.timestamp(map['updatedAt'], 'updatedAt'),
        origin: RecordOrigin.fromMap(map['origin']),
      );

  @override
  final String areaCellId;
  final double latitude;
  final double longitude;
  final double averageDb;
  final int sampleCount;
  final int sessionCount;
  final int hornEvents;
  final TimeWindow window;
  final DateTime windowStart;
  final DateTime windowEnd;
  final DateTime updatedAt;
  @override
  final RecordOrigin origin;

  @override
  String get id =>
      '${areaCellId}_${window.name}_${RecordTimestamp(windowStart).toIso8601String()}';

  RecordTimestamp get updatedTimestamp => RecordTimestamp(updatedAt);

  /// Evidence strength derived from sample and distinct-session coverage.
  HotspotConfidence get confidence => HotspotConfidence.forAggregate(
        sampleCount: sampleCount,
        sessionCount: sessionCount,
      );

  bool get isSingleReading => sampleCount <= 1 || sessionCount <= 1;

  /// True only when multiple samples from multiple distinct sessions back this
  /// aggregate. Never a claim of calibrated accuracy or proof.
  bool get hasSufficientData => confidence.isEvidence;

  /// Percentage of the strong sample-count coverage target reached (0–100).
  int get sampleCoveragePercent =>
      (sampleCount * 100 ~/ HotspotConfidence.strongSampleTarget).clamp(0, 100);

  /// Percentage of the strong session-count coverage target reached (0–100).
  int get sessionCoveragePercent =>
      (sessionCount * 100 ~/ HotspotConfidence.strongSessionTarget).clamp(0, 100);

  String get coverageSummary =>
      '$sampleCount samples from $sessionCount distinct sessions · '
      '${sampleCoveragePercent}% sample coverage · '
      '${sessionCoveragePercent}% session coverage';

  @override
  Map<String, Object?> toMap() => <String, Object?>{
        'areaCellId': areaCellId,
        'latitude': latitude,
        'longitude': longitude,
        'averageDb': averageDb,
        'sampleCount': sampleCount,
        'sessionCount': sessionCount,
        'hornEvents': hornEvents,
        'window': window.name,
        'windowStart': RecordTimestamp(windowStart).toIso8601String(),
        'windowEnd': RecordTimestamp(windowEnd).toIso8601String(),
        'updatedAt': updatedTimestamp.toIso8601String(),
        'origin': origin.name,
      };

  NoiseHotspot copyWith({
    String? areaCellId,
    double? latitude,
    double? longitude,
    double? averageDb,
    int? sampleCount,
    int? sessionCount,
    int? hornEvents,
    TimeWindow? window,
    DateTime? windowStart,
    DateTime? windowEnd,
    DateTime? updatedAt,
    RecordOrigin? origin,
  }) =>
      NoiseHotspot(
        areaCellId: areaCellId ?? this.areaCellId,
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        averageDb: averageDb ?? this.averageDb,
        sampleCount: sampleCount ?? this.sampleCount,
        sessionCount: sessionCount ?? this.sessionCount,
        hornEvents: hornEvents ?? this.hornEvents,
        window: window ?? this.window,
        windowStart: windowStart ?? this.windowStart,
        windowEnd: windowEnd ?? this.windowEnd,
        updatedAt: updatedAt ?? this.updatedAt,
        origin: origin ?? this.origin,
      );
}
