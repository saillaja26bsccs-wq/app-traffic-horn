import 'record_origin.dart';

/// Common base for all typed, serializable HonkLess records.
///
/// [origin] makes sample/demo content distinguishable from records produced
/// by the user's own device activity at every layer (storage, domain, UI).
abstract class RecordModel {
  const RecordModel();

  String get id;
  RecordOrigin get origin;

  Map<String, Object?> toMap();

  bool get isUserGenerated => origin.isUserGenerated;
  bool get isIllustrative => origin.isIllustrative;

  static RecordOrigin originFrom(Map<String, Object?> map) =>
      RecordOrigin.fromMap(map['origin']);
}
