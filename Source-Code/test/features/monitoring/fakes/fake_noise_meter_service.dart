import 'dart:async';

import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/monitoring/domain/models/relative_noise_estimate.dart';
import 'package:honkless/features/monitoring/domain/services/monitoring_services.dart';

/// Deterministic in-memory meter for controller and widget tests.
/// Emits only numeric [RelativeNoiseEstimate] values; never fabricates audio.
class FakeNoiseMeterService implements NoiseMeterService {
  FakeNoiseMeterService({
    this.accessResult = MicrophoneAccessResult.started,
    this.confidence = MeasurementConfidence.moderate,
    this.limitations = const {MeasurementLimitation.noCalibration},
  });

  final _controller = StreamController<RelativeNoiseEstimate>.broadcast();

  /// Permission/capture outcome returned by [start] in tests.
  MicrophoneAccessResult accessResult;

  /// Signal-quality indicator attached to emitted estimates.
  MeasurementConfidence confidence;

  /// Limitations attached to emitted estimates.
  Set<MeasurementLimitation> limitations;

  int startCalls = 0;
  int stopCalls = 0;
  bool get isStarted => startCalls > stopCalls;

  @override
  Stream<RelativeNoiseEstimate> get readings => _controller.stream;

  @override
  Future<MicrophoneAccessResult> start() async {
    if (accessResult == MicrophoneAccessResult.started) startCalls++;
    return accessResult;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> dispose() async => _controller.close();

  void emitError(Object error) {
    if (!isStarted) return;
    _controller.addError(error);
  }

  void emit(
    double db, {
    DateTime? at,
    MeasurementConfidence? confidence,
    Set<MeasurementLimitation>? limitations,
  }) {
    if (!isStarted) return;
    final level = db.clamp(0.0, 140.0).toDouble();
    _controller.add(
      RelativeNoiseEstimate(
        timestamp: at ?? DateTime.now(),
        rawLevel: level,
        smoothedLevel: level,
        rmsAmplitude: 0.1,
        peakAmplitude: 0.1,
        samplesUsed: 64,
        bufferCount: 5,
        confidence: confidence ?? this.confidence,
        limitations: limitations ?? this.limitations,
      ),
    );
  }
}

class RecordingSessionRepository implements NoiseSessionRepository {
  final List<NoiseSession> sessions = [];

  @override
  Future<void> saveSession(NoiseSession session) async => sessions.add(session);

  @override
  Future<List<NoiseSession>> getRecentSessions({int limit = 50}) async =>
      sessions.take(limit).toList(growable: false);

  @override
  Future<void> deleteAll() async => sessions.clear();
}
