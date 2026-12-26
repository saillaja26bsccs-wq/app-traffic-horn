import '../../../../core/models/model_validation.dart';
import '../../../../core/models/record_model.dart';
import '../../../../core/models/record_origin.dart';
import '../../../../core/models/record_timestamp.dart';

/// Type of nearby location a zone is associated with. Describes context only;
/// it does not itself imply any legal restriction.
enum ZoneCategory {
  hospital,
  school,
  other;

  String get label => switch (this) {
        ZoneCategory.hospital => 'Hospital area',
        ZoneCategory.school => 'School area',
        ZoneCategory.other => 'Other relevant location',
      };
}

enum ZoneStatus { verified, pending, rejected }

/// Designated no-honking zone record near hospitals, schools or other relevant
/// locations.
///
/// Only [RecordOrigin.userGenerated] records from an authoritative feed can be
/// [ZoneStatus.verified], and they must carry a named [source], [verifier] and
/// [verifiedAt]. Seed/demo entries carry [RecordOrigin.sample] and are always
/// labelled as demonstrations: they are never marked verified and never assert
/// official restrictions. Locally submitted suggestions remain
/// [ZoneStatus.pending] until an authoritative feed verifies them.
class NoHonkingZone extends RecordModel {
  NoHonkingZone._({
    required this.id,
    required this.name,
    required this.category,
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
    required this.ruleText,
    required this.effectiveHours,
    required this.status,
    required this.source,
    required this.verifier,
    required this.verifiedAt,
    required this.updatedAt,
    required this.origin,
  });

  factory NoHonkingZone({
    required String id,
    required String name,
    required ZoneCategory category,
    required double latitude,
    required double longitude,
    required double radiusMeters,
    required String ruleText,
    String? effectiveHours,
    required ZoneStatus status,
    required String source,
    String? verifier,
    DateTime? verifiedAt,
    required DateTime updatedAt,
    RecordOrigin origin = RecordOrigin.sample,
  }) {
    final validatedStatus = ModelValidation.enumValue(
      status,
      'status',
      ZoneStatus.values,
    );
    final validatedVerifiedAt = ModelValidation.optionalTimestamp(
      verifiedAt,
      'verifiedAt',
    );
    final attributedSource = ModelValidation.nonEmptyString(source, 'source');
    final attributedVerifier =
        ModelValidation.optionalString(verifier, 'verifier');
    ModelValidation.check(
      validatedStatus != ZoneStatus.verified ||
          (validatedVerifiedAt != null &&
              attributedVerifier != null &&
              origin.isUserGenerated),
      'verified zones require attributed source, verifier, verifiedAt '
          'and a non-demonstration origin',
      code: 'verifiedAt',
    );
    return NoHonkingZone._(
      id: ModelValidation.nonEmptyString(id, 'id'),
      name: ModelValidation.nonEmptyString(name, 'name'),
      category: ModelValidation.enumValue(
        category,
        'category',
        ZoneCategory.values,
      ),
      latitude: ModelValidation.latitude(latitude, 'latitude'),
      longitude: ModelValidation.longitude(longitude, 'longitude'),
      radiusMeters: ModelValidation.finiteDouble(
        radiusMeters,
        'radiusMeters',
        min: 1,
        max: 10000,
      ),
      ruleText: ModelValidation.nonEmptyString(ruleText, 'ruleText'),
      effectiveHours: ModelValidation.optionalString(
        effectiveHours,
        'effectiveHours',
      ),
      status: validatedStatus,
      source: attributedSource,
      verifier: attributedVerifier,
      verifiedAt: validatedVerifiedAt,
      updatedAt: ModelValidation.timestamp(updatedAt, 'updatedAt'),
      origin: origin,
    );
  }

  factory NoHonkingZone.fromMap(Map<String, Object?> map) => NoHonkingZone(
        id: ModelValidation.nonEmptyString(
          map['id'] ?? '',
          'id',
        ),
        name: ModelValidation.nonEmptyString(
          map['name'] ?? '',
          'name',
        ),
        category: ModelValidation.enumValue(
          map['category'],
          'category',
          ZoneCategory.values,
          fallback: ZoneCategory.other,
        ),
        latitude: ModelValidation.latitude(map['latitude'], 'latitude'),
        longitude: ModelValidation.longitude(map['longitude'], 'longitude'),
        radiusMeters: ModelValidation.finiteDouble(
          map['radiusMeters'],
          'radiusMeters',
          min: 1,
          max: 10000,
        ),
        ruleText: ModelValidation.nonEmptyString(
          map['ruleText'] ?? '',
          'ruleText',
        ),
        effectiveHours: ModelValidation.optionalString(
          map['effectiveHours'],
          'effectiveHours',
        ),
        status: ModelValidation.enumValue(
          map['status'],
          'status',
          ZoneStatus.values,
          fallback: ZoneStatus.pending,
        ),
        source: ModelValidation.nonEmptyString(
          map['source'] ?? '',
          'source',
        ),
        verifier: ModelValidation.optionalString(map['verifier'], 'verifier'),
        verifiedAt: ModelValidation.optionalTimestamp(
          map['verifiedAt'],
          'verifiedAt',
        ),
        updatedAt: ModelValidation.optionalTimestamp(
              map['updatedAt'],
              'updatedAt',
            ) ??
            DateTime.utc(ModelValidation.minYear, 1, 1),
        origin: RecordOrigin.fromMap(map['origin']),
      );

  @override
  final String id;
  final String name;
  final ZoneCategory category;
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final String ruleText;
  final String? effectiveHours;
  final ZoneStatus status;
  final String source;
  final String? verifier;
  final DateTime? verifiedAt;
  final DateTime updatedAt;
  @override
  final RecordOrigin origin;

  RecordTimestamp? get verifiedTimestamp => verifiedAt == null
      ? null
      : RecordTimestamp(verifiedAt!);
  RecordTimestamp get updatedTimestamp => RecordTimestamp(updatedAt);

  /// True for seeded/demonstration entries that must be labelled as such.
  bool get isDemonstration => origin.isIllustrative;

  /// True only for attributed, verified records from real authoritative data.
  bool get isOfficial =>
      status == ZoneStatus.verified &&
      origin.isUserGenerated &&
      verifier != null &&
      verifiedAt != null;

  @override
  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'name': name,
        'category': category.name,
        'latitude': latitude,
        'longitude': longitude,
        'radiusMeters': radiusMeters,
        'ruleText': ruleText,
        'effectiveHours': effectiveHours,
        'status': status.name,
        'source': source,
        'verifier': verifier,
        'verifiedAt': verifiedTimestamp?.toIso8601String(),
        'updatedAt': updatedTimestamp.toIso8601String(),
        'origin': origin.name,
      };

  NoHonkingZone copyWith({
    String? id,
    String? name,
    ZoneCategory? category,
    double? latitude,
    double? longitude,
    double? radiusMeters,
    String? ruleText,
    String? effectiveHours,
    ZoneStatus? status,
    String? source,
    String? verifier,
    DateTime? verifiedAt,
    DateTime? updatedAt,
    RecordOrigin? origin,
  }) =>
      NoHonkingZone(
        id: id ?? this.id,
        name: name ?? this.name,
        category: category ?? this.category,
        latitude: latitude ?? this.latitude,
        longitude: longitude ?? this.longitude,
        radiusMeters: radiusMeters ?? this.radiusMeters,
        ruleText: ruleText ?? this.ruleText,
        effectiveHours: effectiveHours ?? this.effectiveHours,
        status: status ?? this.status,
        source: source ?? this.source,
        verifier: verifier ?? this.verifier,
        verifiedAt: verifiedAt ?? this.verifiedAt,
        updatedAt: updatedAt ?? this.updatedAt,
        origin: origin ?? this.origin,
      );
}
