import '../../../../core/models/model_validation.dart';
import '../../../../core/models/record_model.dart';
import '../../../../core/models/record_origin.dart';
import '../../../../core/models/record_timestamp.dart';
import '../../../../core/utils/geo_cell_utils.dart';
import 'noise_reading.dart';

export 'noise_reading.dart';

/// Heuristically detected horn spike attached to a monitoring session.
class HornEvent extends RecordModel {
  HornEvent._({
    required this.timestamp,
    required this.peakDb,
    required this.confidence,
    required this.origin,
  });

  factory HornEvent({
    required DateTime timestamp,
    required double peakDb,
    required double confidence,
    RecordOrigin origin = RecordOrigin.userGenerated,
  }) {
    return HornEvent._(
      timestamp: ModelValidation.timestamp(timestamp, 'timestamp'),
      peakDb: ModelValidation.db(peakDb, 'peakDb'),
      confidence: ModelValidation.finiteDouble(
        confidence,
        'confidence',
        min: 0,
        max: 1,
      ),
      origin: origin,
    );
  }

  factory HornEvent.fromMap(Map<String, Object?> map) => HornEvent(
        timestamp: ModelValidation.timestamp(map['timestamp'], 'timestamp'),
        peakDb: ModelValidation.db(map['peakDb'], 'peakDb'),
        confidence: ModelValidation.finiteDouble(
          map['confidence'],
          'confidence',
          min: 0,
          max: 1,
        ),
        origin: RecordOrigin.fromMap(map['origin']),
      );

  final DateTime timestamp;
  final double peakDb;
  /// Heuristic confidence in 0..1, not a calibrated classification probability.
  final double confidence;
  @override
  final RecordOrigin origin;

  RecordTimestamp get recordedAt => RecordTimestamp(timestamp);

  @override
  String get id => 'horn_${recordedAt.toIso8601String()}';

  @override
  Map<String, Object?> toMap() => <String, Object?>{
        'timestamp': recordedAt.toIso8601String(),
        'peakDb': peakDb,
        'confidence': confidence,
        'origin': origin.name,
      };
}

/// How a monitoring session ended, so interruptions are visible in summaries
/// and never mistaken for a complete, uninterrupted measurement.
enum SessionEndReason {
  userStopped,
  backgrounded,
  navigation,
  permissionRevoked,
  streamError,
  streamStalled,
}

extension SessionEndReasonX on SessionEndReason {
  String get label => switch (this) {
        SessionEndReason.userStopped => 'Stopped by you',
        SessionEndReason.backgrounded => 'App backgrounded',
        SessionEndReason.navigation => 'Navigated away',
        SessionEndReason.permissionRevoked => 'Microphone permission revoked',
        SessionEndReason.streamError => 'Microphone interrupted',
        SessionEndReason.streamStalled => 'Microphone stopped responding',
      };

  bool get isInterruption => this != SessionEndReason.userStopped;
}

/// Numeric summary of one completed monitoring session.
///
/// Raw audio is never stored; only derived estimates, counts, UTC timestamps,
/// active duration and an optional coarse [areaCellId] are persisted. [origin]
/// separates real user-generated sessions from illustrative [RecordOrigin.demo]
/// content.
class NoiseSession extends RecordModel {
  NoiseSession._({
    required this.id,
    required this.startedAt,
    required this.endedAt,
    required this.averageDb,
    required this.peakDb,
    required this.hornCount,
    required this.sampleCount,
    required this.areaCellId,
    required this.isValid,
    required this.origin,
    required this.activeDuration,
    required this.pauseCount,
    required this.endReason,
    required this.label,
  });

  factory NoiseSession({
    required String id,
    required DateTime startedAt,
    DateTime? endedAt,
    required double averageDb,
    required double peakDb,
    required int hornCount,
    required int sampleCount,
    String? areaCellId,
    bool isValid = true,
    RecordOrigin origin = RecordOrigin.userGenerated,
    Duration? activeDuration,
    int pauseCount = 0,
    SessionEndReason endReason = SessionEndReason.userStopped,
    String? label,
  }) {
    final start = ModelValidation.timestamp(startedAt, 'startedAt');
    final end = ModelValidation.optionalTimestamp(endedAt, 'endedAt');
    final avg = ModelValidation.db(averageDb, 'averageDb');
    final peak = ModelValidation.db(peakDb, 'peakDb');
    final wallClock = (end ?? start).difference(start);
    final active = activeDuration ?? wallClock;
    ModelValidation.check(
      end == null || !end.isBefore(start),
      'endedAt must not precede startedAt',
      code: 'endedAt',
    );
    ModelValidation.check(
      avg <= peak,
      'averageDb must not exceed peakDb',
      code: 'averageDb',
    );
    ModelValidation.check(
      active >= Duration.zero && active <= wallClock,
      'activeDuration must be between zero and the session wall-clock duration',
      code: 'activeDuration',
    );
    ModelValidation.check(
      areaCellId == null || GeoCellUtils.isCoarseCellId(areaCellId),
      'areaCellId must be a broad two-decimal area cell ID',
      code: 'areaCellId',
    );
    return NoiseSession._(
      id: ModelValidation.nonEmptyString(id, 'id'),
      startedAt: start,
      endedAt: end,
      averageDb: avg,
      peakDb: peak,
      hornCount: ModelValidation.finiteInt(hornCount, 'hornCount'),
      sampleCount: ModelValidation.finiteInt(sampleCount, 'sampleCount'),
      areaCellId: ModelValidation.optionalString(areaCellId, 'areaCellId'),
      isValid: ModelValidation.boolean(isValid, 'isValid', fallback: true),
      origin: origin,
      activeDuration: active,
      pauseCount: ModelValidation.finiteInt(pauseCount, 'pauseCount'),
      endReason: endReason,
      label: ModelValidation.optionalString(
        label?.trim(),
        'label',
        maxLength: ModelValidation.maxPersonalLabelLength,
      ),
    );
  }

  factory NoiseSession.fromMap(Map<String, Object?> map) => NoiseSession(
        id: ModelValidation.nonEmptyString(map['id'], 'id'),
        startedAt: ModelValidation.timestamp(map['startedAt'], 'startedAt'),
        endedAt: ModelValidation.optionalTimestamp(map['endedAt'], 'endedAt'),
        averageDb: ModelValidation.db(map['averageDb'], 'averageDb'),
        peakDb: ModelValidation.db(map['peakDb'], 'peakDb'),
        hornCount: ModelValidation.finiteInt(map['hornCount'], 'hornCount'),
        sampleCount: ModelValidation.finiteInt(map['sampleCount'], 'sampleCount'),
        areaCellId: ModelValidation.optionalString(
          map['areaCellId'],
          'areaCellId',
        ),
        isValid: ModelValidation.boolean(
          map['isValid'],
          'isValid',
          fallback: true,
        ),
        origin: RecordOrigin.fromMap(map['origin']),
        activeDuration: map['activeDurationSeconds'] == null
            ? null
            : Duration(
                seconds: ModelValidation.finiteInt(
                  map['activeDurationSeconds'],
                  'activeDurationSeconds',
                ),
              ),
        pauseCount: ModelValidation.finiteInt(
          map['pauseCount'] ?? 0,
          'pauseCount',
        ),
        endReason: ModelValidation.enumValue(
          map['endReason'],
          'endReason',
          SessionEndReason.values,
          fallback: SessionEndReason.userStopped,
        ),
        label: ModelValidation.optionalString(
          map['label'],
          'label',
          maxLength: ModelValidation.maxPersonalLabelLength,
        ),
      );

  @override
  final String id;
  final DateTime startedAt;
  final DateTime? endedAt;
  final double averageDb;
  final double peakDb;
  final int hornCount;
  final int sampleCount;
  /// Broad ~2.2 km map area cell; precise coordinates, routes and travel
  /// histories are never persisted.
  final String? areaCellId;
  final bool isValid;
  @override
  final RecordOrigin origin;

  /// Monitored time excluding pauses. Defaults to [duration] for legacy rows.
  final Duration activeDuration;
  final int pauseCount;
  final SessionEndReason endReason;
  /// Optional short personal label; never derived from or containing audio.
  final String? label;

  RecordTimestamp get startedTimestamp => RecordTimestamp(startedAt);
  RecordTimestamp? get endedTimestamp => endedAt == null
      ? null
      : RecordTimestamp(endedAt!);

  /// Wall-clock span between real UTC start and end timestamps (includes pauses).
  Duration get duration => (endedAt ?? startedAt).difference(startedAt);

  @override
  Map<String, Object?> toMap() => <String, Object?>{
        'id': id,
        'startedAt': startedTimestamp.toIso8601String(),
        'endedAt': endedTimestamp?.toIso8601String(),
        'averageDb': averageDb,
        'peakDb': peakDb,
        'hornCount': hornCount,
        'sampleCount': sampleCount,
        'areaCellId': areaCellId,
        'isValid': isValid,
        'origin': origin.name,
        'activeDurationSeconds': activeDuration.inSeconds,
        'pauseCount': pauseCount,
        'endReason': endReason.name,
        if (label != null) 'label': label,
      };

  NoiseSession copyWith({
    String? id,
    DateTime? startedAt,
    DateTime? endedAt,
    double? averageDb,
    double? peakDb,
    int? hornCount,
    int? sampleCount,
    String? areaCellId,
    bool? isValid,
    RecordOrigin? origin,
    Duration? activeDuration,
    int? pauseCount,
    SessionEndReason? endReason,
    String? label,
    bool clearLabel = false,
    bool clearAreaCell = false,
  }) =>
      NoiseSession(
        id: id ?? this.id,
        startedAt: startedAt ?? this.startedAt,
        endedAt: endedAt ?? this.endedAt,
        averageDb: averageDb ?? this.averageDb,
        peakDb: peakDb ?? this.peakDb,
        hornCount: hornCount ?? this.hornCount,
        sampleCount: sampleCount ?? this.sampleCount,
        areaCellId: clearAreaCell ? null : (areaCellId ?? this.areaCellId),
        isValid: isValid ?? this.isValid,
        origin: origin ?? this.origin,
        activeDuration: activeDuration ?? this.activeDuration,
        pauseCount: pauseCount ?? this.pauseCount,
        endReason: endReason ?? this.endReason,
        label: clearLabel ? null : (label ?? this.label),
      );
}
