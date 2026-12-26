/// Provenance of a stored or displayed record.
///
/// Only [userGenerated] records come from the user's own device activity.
/// [demo] records are illustrative in-app examples and [sample] records are
/// seeded reference data. Illustrative records must never be aggregated into
/// hotspots, awarded points, or presented as measurements.
enum RecordOrigin {
  userGenerated,
  demo,
  sample;

  bool get isUserGenerated => this == RecordOrigin.userGenerated;
  bool get isIllustrative => this != RecordOrigin.userGenerated;

  String get label => switch (this) {
        RecordOrigin.userGenerated => 'Your data',
        RecordOrigin.demo => 'Demo',
        RecordOrigin.sample => 'Sample',
      };

  static RecordOrigin fromMap(Object? value, [String field = 'origin']) {
    if (value == null) return RecordOrigin.userGenerated;
    final raw = value is String ? value : '$value';
    for (final origin in values) {
      if (origin.name == raw) return origin;
    }
    throw FormatException('Unknown $field: $raw');
  }
}
