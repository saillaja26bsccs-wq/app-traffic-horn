/// Strict but reusable validation and map-decoding helpers for typed models.
///
/// Invalid persisted or seed data throws [FormatException] instead of silently
/// becoming NaN, negative counts or malformed timestamps.
abstract final class ModelValidation {
  static const int minYear = 2000;
  static const int maxYear = 2100;
  static const double maxDb = 140;
  /// Maximum length of an optional user-authored personal label so saved data
  /// stays minimal and free-form notes cannot become a second audio transcript.
  static const int maxPersonalLabelLength = 60;

  static String nonEmptyString(
    Object? value,
    String field, {
    int maxLength = 500,
  }) {
    if (value is! String || value.trim().isEmpty) {
      throw FormatException('$field must be a non-empty string');
    }
    if (value.length > maxLength) {
      throw FormatException('$field exceeds $maxLength characters');
    }
    return value;
  }

  static String? optionalString(
    Object? value,
    String field, {
    int maxLength = 500,
  }) {
    if (value == null) return null;
    return nonEmptyString(value, field, maxLength: maxLength);
  }

  static double finiteDouble(
    Object? value,
    String field, {
    double min = double.negativeInfinity,
    double max = double.infinity,
  }) {
    final number = value is num ? value.toDouble() : null;
    if (number == null || !number.isFinite) {
      throw FormatException('$field must be a finite number');
    }
    if (number < min || number > max) {
      throw FormatException('$field must be between $min and $max');
    }
    return number;
  }

  static int finiteInt(
    Object? value,
    String field, {
    int min = 0,
    int max = 1 << 30,
  }) {
    final number = value is num ? value.toDouble() : null;
    if (number == null || !number.isFinite || number != number.roundToDouble()) {
      throw FormatException('$field must be an integer');
    }
    final intValue = number.toInt();
    if (intValue < min || intValue > max) {
      throw FormatException('$field must be between $min and $max');
    }
    return intValue;
  }

  static bool boolean(Object? value, String field, {bool fallback = false}) {
    if (value == null) return fallback;
    if (value is! bool) throw FormatException('$field must be a boolean');
    return value;
  }

  static DateTime timestamp(Object? value, String field) {
    final parsed = switch (value) {
      DateTime() => value,
      String() => DateTime.tryParse(value),
      _ => null,
    };
    if (parsed == null) {
      throw FormatException('$field must be a valid ISO-8601 timestamp');
    }
    if (parsed.year < minYear || parsed.year > maxYear) {
      throw FormatException('$field year must be between $minYear and $maxYear');
    }
    return parsed.toUtc();
  }

  static DateTime? optionalTimestamp(Object? value, String field) =>
      value == null ? null : timestamp(value, field);

  static Map<String, Object?> map(Object? value, String field) {
    if (value is! Map) throw FormatException('$field must be a map');
    return value.map(
      (key, dynamicValue) =>
          MapEntry(key.toString(), dynamicValue as Object?),
    );
  }

  static Map<String, Object?>? optionalMap(Object? value, String field) =>
      value == null ? null : map(value, field);

  static T enumValue<T extends Enum>(
    Object? value,
    String field,
    List<T> values, {
    T? fallback,
  }) {
    if (value == null && fallback != null) return fallback;
    final raw = value is String ? value : '$value';
    for (final item in values) {
      if (item.name == raw) return item;
    }
    throw FormatException('Unknown $field: $raw');
  }

  static double db(Object? value, String field) =>
      finiteDouble(value, field, min: 0, max: maxDb);

  static double latitude(Object? value, String field) =>
      finiteDouble(value, field, min: -90, max: 90);

  static double longitude(Object? value, String field) =>
      finiteDouble(value, field, min: -180, max: 180);

  static void check(
    bool condition,
    String message, {
    String code = 'invalid_model',
  }) {
    if (!condition) {
      throw FormatException('$code: $message');
    }
  }
}
