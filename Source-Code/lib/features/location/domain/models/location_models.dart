import '../../../../core/models/model_validation.dart';
import '../../../../core/models/record_model.dart';
import '../../../../core/models/record_origin.dart';
import '../../../../core/models/record_timestamp.dart';
import '../../../../core/utils/geo_cell_utils.dart';

/// Ephemeral precise position used only to derive a coarse area cell.
///
/// Privacy: never persist or transmit [LocationPoint] — it exists in memory
/// solely for [AreaCellMapper] and is discarded immediately afterwards.
class LocationPoint {
  factory LocationPoint({
    required double latitude,
    required double longitude,
    double? accuracyMeters,
    required DateTime timestamp,
  }) =>
      LocationPoint._(
        latitude: ModelValidation.latitude(latitude, 'latitude'),
        longitude: ModelValidation.longitude(longitude, 'longitude'),
        accuracyMeters: accuracyMeters == null
            ? null
            : ModelValidation.finiteDouble(
                accuracyMeters,
                'accuracyMeters',
                min: 0,
              ),
        timestamp: ModelValidation.timestamp(timestamp, 'timestamp'),
      );

  const LocationPoint._({
    required this.latitude,
    required this.longitude,
    required this.accuracyMeters,
    required this.timestamp,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime timestamp;

  RecordTimestamp get recordedAt => RecordTimestamp(timestamp);

  LocationPoint copyWith({
    double? latitude,
    double? longitude,
    double? accuracyMeters,
    DateTime? timestamp,
  }) =>
      LocationPoint(
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        accuracyMeters: accuracyMeters ?? this.accuracyMeters,
        timestamp: timestamp ?? this.timestamp,
      );
}

/// Broad, privacy-preserving map area (~2.2 km across) derived from a
/// [LocationPoint]. Only the broad cell id and rounded center are stored;
/// exact coordinates, continuous routes and home/work locations are never
/// persisted or shared.
class CoarseAreaCell extends RecordModel {
  CoarseAreaCell._({
    required this.id,
    required this.centerLat,
    required this.centerLng,
    required this.resolvedAt,
    required this.origin,
  });

  factory CoarseAreaCell({
    required String id,
    required double centerLat,
    required double centerLng,
    DateTime? resolvedAt,
    RecordOrigin origin = RecordOrigin.userGenerated,
  }) {
    ModelValidation.check(
      GeoCellUtils.isCoarseCellId(id),
      'id must be a broad two-decimal area cell ID',
      code: 'id',
    );
    final center = GeoCellUtils.centerForCellId(id)!;
    ModelValidation.check(
      centerLat == center.lat && centerLng == center.lng,
      'centerLat/centerLng must equal the broad area cell center',
      code: 'centerLat',
    );
    return CoarseAreaCell._(
      id: id,
      centerLat: ModelValidation.latitude(centerLat, 'centerLat'),
      centerLng: ModelValidation.longitude(centerLng, 'centerLng'),
      resolvedAt: ModelValidation.optionalTimestamp(resolvedAt, 'resolvedAt'),
      origin: origin,
    );
  }

  factory CoarseAreaCell.fromMap(Map<String, Object?> map) => CoarseAreaCell(
        id: ModelValidation.nonEmptyString(map['id'], 'id'),
        centerLat: ModelValidation.latitude(map['centerLat'], 'centerLat'),
        centerLng: ModelValidation.longitude(map['centerLng'], 'centerLng'),
        resolvedAt: ModelValidation.optionalTimestamp(
          map['resolvedAt'],
          'resolvedAt',
        ),
        origin: RecordOrigin.fromMap(map['origin']),
      );

  /// Approximate width of a broad area cell in meters.
  static const double approximateWidthMeters = 2200;

  @override
  final String id;
  final double centerLat;
  final double centerLng;
  final DateTime? resolvedAt;
  @override
  final RecordOrigin origin;

  RecordTimestamp? get resolvedTimestamp => resolvedAt == null
      ? null
      : RecordTimestamp(resolvedAt!);

  @override
  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'centerLat': centerLat,
        'centerLng': centerLng,
        'resolvedAt': resolvedTimestamp?.toIso8601String(),
        'origin': origin.name,
      };

  CoarseAreaCell copyWith({
    String? id,
    double? centerLat,
    double? centerLng,
    DateTime? resolvedAt,
    RecordOrigin? origin,
  }) =>
      CoarseAreaCell(
        id: id ?? this.id,
        centerLat: centerLat ?? this.centerLat,
        centerLng: centerLng ?? this.centerLng,
        resolvedAt: resolvedAt ?? this.resolvedAt,
        origin: origin ?? this.origin,
      );
}

/// Backwards-compatible name for [CoarseAreaCell].
typedef AreaCell = CoarseAreaCell;
