import 'model_validation.dart';

/// Validated UTC timestamp value object for record serialization.
///
/// Normalizes any input [DateTime] to UTC so stored ISO-8601 strings are
/// unambiguous across devices and time zones. Converts back to local time only
/// at display boundaries.
class RecordTimestamp implements Comparable<RecordTimestamp> {
  RecordTimestamp._(this.utc);

  factory RecordTimestamp(DateTime value) {
    ModelValidation.timestamp(value, 'timestamp');
    return RecordTimestamp._(value.toUtc());
  }

  factory RecordTimestamp.now() => RecordTimestamp(DateTime.now());

  factory RecordTimestamp.parse(Object? value, [String field = 'timestamp']) =>
      RecordTimestamp(ModelValidation.timestamp(value, field));

  /// Always UTC.
  final DateTime utc;

  DateTime toLocal() => utc.toLocal();

  String toIso8601String() => utc.toIso8601String();

  @override
  int compareTo(RecordTimestamp other) => utc.compareTo(other.utc);

  @override
  bool operator ==(Object other) =>
      other is RecordTimestamp && other.utc == utc;

  @override
  int get hashCode => utc.hashCode;

  @override
  String toString() => 'RecordTimestamp(${toIso8601String()})';
}
