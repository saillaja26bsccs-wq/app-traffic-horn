import '../models/noise_reading.dart';
import '../models/noise_session.dart';
import '../models/relative_noise_estimate.dart';

/// Result of requesting microphone access at the point of use.
enum MicrophoneAccessResult {
  /// Permission granted and the capture stream is active.
  started,
  /// User denied the runtime permission.
  denied,
  /// Permission is blocked in device settings.
  blocked,
  /// Microphone capture is unavailable (e.g. Chrome web preview).
  unavailable,
}

/// Domain contract for microphone/noise capture. Implementations may use
/// `audio_streamer` plus [RelativeNoiseEstimator].
///
/// [start] must request microphone permission at the point of use, emit only
/// numeric [RelativeNoiseEstimate] values derived locally, and never expose,
/// store or transcribe audio. [stop] must release the microphone resource.
abstract class NoiseMeterService {
  Stream<RelativeNoiseEstimate> get readings;
  Future<MicrophoneAccessResult> start();
  Future<void> stop();
  Future<void> dispose();
}

/// Optional mixin/interface implemented by meter services that can expose an
/// exact, user-facing failure reason (for example, HTTPS required, permission
/// blocked in browser settings, or microphone busy).
abstract interface class NoiseMeterErrorReporter {
  String? get lastErrorMessage;
}

/// Domain contract for horn-like event detection (pure logic + configurable thresholds).
abstract class HornDetector {
  /// Returns a horn event when the reading window indicates a horn-like spike.
  HornEvent? evaluate(NoiseReading reading);
  void reset();
}
