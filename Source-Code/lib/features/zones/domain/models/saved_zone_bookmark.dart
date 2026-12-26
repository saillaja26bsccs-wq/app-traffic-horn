import '../../../../core/models/model_validation.dart';
import '../../../../core/models/record_model.dart';
import '../../../../core/models/record_origin.dart';
import '../../../../core/models/record_timestamp.dart';

/// Minimal user-controlled bookmark referencing an existing no-honking zone.
///
/// Persists only the zone ID, an optional short personal label and the UTC save
/// time. Zone coordinates, rules, sources and verification status are resolved
/// from the zone data itself and are never duplicated here.
class SavedZoneBookmark extends RecordModel {
  SavedZoneBookmark._({
    required this.zoneId,
    required this.label,
    required this.savedAt,
  });

  factory SavedZoneBookmark({
    required String zoneId,
    String? label,
    DateTime? savedAt,
  }) {
    final trimmed = label?.trim();
    final cleanedLabel = trimmed == null || trimmed.isEmpty ? null : trimmed;
    return SavedZoneBookmark._(
      zoneId: ModelValidation.nonEmptyString(zoneId, 'zoneId', maxLength: 200),
      label: ModelValidation.optionalString(
        cleanedLabel,
        'label',
        maxLength: ModelValidation.maxPersonalLabelLength,
      ),
      savedAt: savedAt == null
          ? DateTime.now().toUtc()
          : ModelValidation.timestamp(savedAt, 'savedAt'),
    );
  }

  factory SavedZoneBookmark.fromMap(Map<String, Object?> map) =>
      SavedZoneBookmark(
        zoneId: ModelValidation.nonEmptyString(map['zoneId'], 'zoneId'),
        label: ModelValidation.optionalString(
          map['label'],
          'label',
          maxLength: ModelValidation.maxPersonalLabelLength,
        ),
        savedAt: ModelValidation.timestamp(map['savedAt'], 'savedAt'),
      );

  final String zoneId;
  final String? label;
  final DateTime savedAt;

  @override
  String get id => 'bookmark:$zoneId';

  @override
  RecordOrigin get origin => RecordOrigin.userGenerated;

  RecordTimestamp get savedTimestamp => RecordTimestamp(savedAt);

  @override
  Map<String, Object?> toMap() => <String, Object?>{
        'zoneId': zoneId,
        if (label != null) 'label': label,
        'savedAt': savedTimestamp.toIso8601String(),
      };

  SavedZoneBookmark copyWith({
    String? label,
    bool clearLabel = false,
    DateTime? savedAt,
  }) {
    final trimmed = label?.trim();
    final cleanedLabel = trimmed == null || trimmed.isEmpty ? null : trimmed;
    return SavedZoneBookmark(
      zoneId: zoneId,
      label: clearLabel ? null : (cleanedLabel ?? this.label),
      savedAt: savedAt ?? this.savedAt,
    );
  }
}
