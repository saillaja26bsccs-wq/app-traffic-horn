import '../../../core/models/model_validation.dart';
import '../../../core/models/record_origin.dart';
import '../domain/models/no_honking_zone.dart';

/// Normalizes demonstration zone rows into clearly labelled, non-authoritative
/// entries. Seed JSON can never assert an official restriction, hours or
/// verification even if its raw fields would suggest one.
abstract final class ZoneDemoContent {
  static const String source = 'Demonstration data (not an official source)';
  static const String ruleText =
      'Demonstration example only — no official no-honking restriction is '
      'asserted for this location. Follow posted signs and local laws.';
  static const String suggestionSource =
      'User suggestion (not an authoritative source)';

  static NoHonkingZone demonstrationFrom(Map<String, Object?> row) {
    final updatedAt = ModelValidation.optionalTimestamp(
          row['updatedAt'],
          'updatedAt',
        ) ??
        DateTime.utc(ModelValidation.minYear, 1, 1);
    return NoHonkingZone(
      id: ModelValidation.nonEmptyString(row['id'], 'id'),
      name: ModelValidation.nonEmptyString(row['name'], 'name'),
      category: ModelValidation.enumValue(
        row['category'],
        'category',
        ZoneCategory.values,
        fallback: ZoneCategory.other,
      ),
      latitude: ModelValidation.latitude(row['latitude'], 'latitude'),
      longitude: ModelValidation.longitude(row['longitude'], 'longitude'),
      radiusMeters: ModelValidation.finiteDouble(
        row['radiusMeters'],
        'radiusMeters',
        min: 1,
        max: 10000,
      ),
      ruleText: ruleText,
      effectiveHours: null,
      status: ZoneStatus.pending,
      source: source,
      verifier: null,
      verifiedAt: null,
      updatedAt: updatedAt,
      origin: RecordOrigin.sample,
    );
  }
}
