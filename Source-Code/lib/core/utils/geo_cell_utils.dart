/// Maps lat/lng to a broad, privacy-preserving area cell key for aggregated
/// noise reporting. The same area always resolves to the same deterministic ID.
///
/// The default cell is ~0.02 degrees (~2.2 km latitude), far larger than a
/// street address, home/work building or single journey segment. Only this
/// quantized cell ID (and its rounded center) is ever persisted or shared;
/// no precise position, route or sequence of cells is retained.
class GeoCellUtils {
  GeoCellUtils._();

  /// Default broad cell size in degrees (~2.2 km latitude).
  static const double defaultCellPrecision = 0.02;

  /// Rounded center precision (2 decimals) allowed in stored cell IDs.
  static const int storedDecimalPlaces = 2;

  static final RegExp _cellIdPattern = RegExp(
    r'^(-?\d{1,2}\.\d{2})_(-?\d{1,3}\.\d{2})$',
  );

  /// Returns a broad `lat_lng` cell ID rounded to [precision].
  static String cellIdFor(
    double latitude,
    double longitude, {
    double precision = defaultCellPrecision,
  }) {
    final lat = (latitude / precision).round() * precision;
    final lng = (longitude / precision).round() * precision;
    return '${lat.toStringAsFixed(storedDecimalPlaces)}_'
        '${lng.toStringAsFixed(storedDecimalPlaces)}';
  }

  /// True if [cellId] is a valid broad cell with at most 2 decimal places.
  /// Rejects fine-grained coordinates so precise positions cannot slip into
  /// stored session summaries or aggregate reports.
  static bool isCoarseCellId(Object? value) {
    if (value is! String) return false;
    final match = _cellIdPattern.firstMatch(value);
    if (match == null) return false;
    final lat = double.tryParse(match.group(1)!);
    final lng = double.tryParse(match.group(2)!);
    return lat != null &&
        lng != null &&
        lat >= -90 &&
        lat <= 90 &&
        lng >= -180 &&
        lng <= 180;
  }

  /// Parses the broad cell center, or returns null for a malformed cell ID.
  static ({double lat, double lng})? centerForCellId(String cellId) {
    if (!isCoarseCellId(cellId)) return null;
    final parts = cellId.split('_');
    return (
      lat: double.parse(parts[0]),
      lng: double.parse(parts[1]),
    );
  }
}
