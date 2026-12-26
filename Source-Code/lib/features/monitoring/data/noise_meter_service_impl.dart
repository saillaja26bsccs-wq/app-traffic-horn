import 'dart:async';

import 'package:audio_streamer/audio_streamer.dart' as plugin;
import 'package:permission_handler/permission_handler.dart';

import '../../../core/constants/noise_thresholds.dart';
import '../../../core/permissions/permission_service.dart';
import '../domain/models/noise_reading.dart';
import '../domain/models/noise_session.dart';
import '../domain/models/relative_noise_estimate.dart';
import '../domain/services/monitoring_services.dart';
import '../domain/services/relative_noise_estimator.dart';

/// Factory for the plugin's short-lived normalized PCM stream.
/// Injectable so the privacy/lifecycle behavior is unit-testable without a mic.
typedef PcmStreamFactory = Stream<List<double>> Function();

/// Point-of-use microphone service backed by `audio_streamer` and the pure
/// [RelativeNoiseEstimator].
///
/// Privacy guarantees:
/// - Permission is requested ONLY inside [start], which is called when the user
///   explicitly starts/resumes an active monitoring session.
/// - Short-lived PCM buffers (normalized [-1, 1]) are reduced to RMS and a
///   relative level index on-device. Buffers are never retained, written,
///   uploaded or transcribed; only numeric [RelativeNoiseEstimate] values at
///   [NoiseThresholds.sampleInterval] leave this service.
/// - [stop] cancels the plugin subscription so the native audio recorder is
///   released immediately; it is idempotent.
class NoiseMeterServiceImpl implements NoiseMeterService {
  NoiseMeterServiceImpl({
    PermissionService? permissions,
    PcmStreamFactory? streamFactory,
    RelativeNoiseEstimator? estimator,
  })  : _permissions = permissions ?? const PermissionService(),
        _streamFactory = streamFactory ?? _defaultPcmStream,
        _estimator = estimator ?? RelativeNoiseEstimator();

  /// Configures the plugin's Android capture rate before opening its stream,
  /// then returns the short-lived normalized PCM buffer stream.
  static Stream<List<double>> _defaultPcmStream() {
    final streamer = plugin.AudioStreamer();
    streamer.sampleRate = NoiseThresholds.pcmSampleRateHz;
    return streamer.audioStream;
  }

  final PermissionService _permissions;
  final PcmStreamFactory _streamFactory;
  final RelativeNoiseEstimator _estimator;
  final _controller = StreamController<RelativeNoiseEstimate>.broadcast();

  StreamSubscription<List<double>>? _subscription;
  bool _started = false;
  int _generation = 0;
  Future<MicrophoneAccessResult>? _pendingStart;

  @override
  Stream<RelativeNoiseEstimate> get readings => _controller.stream;

  /// True only while the microphone capture stream is subscribed.
  bool get isCapturing => _started;

  @override
  Future<MicrophoneAccessResult> start() {
    if (_started) {
      return Future<MicrophoneAccessResult>.value(
        MicrophoneAccessResult.started,
      );
    }
    final pending = _pendingStart;
    if (pending != null) return pending;
    final attempt = _startOnce();
    _pendingStart = attempt;
    return attempt.whenComplete(() => _pendingStart = null);
  }

  Future<MicrophoneAccessResult> _startOnce() async {
    final generation = ++_generation;
    // Point-of-use permission request: never called during app startup,
    // onboarding, permission status checks, or widget construction.
    final status = await _permissions.requestMicrophone();
    // If stop() ran while the OS dialog was open, do not open the mic at all.
    if (generation != _generation) return MicrophoneAccessResult.denied;
    final result = switch (status.uiState) {
      PermissionUiState.granted => MicrophoneAccessResult.started,
      PermissionUiState.blocked => MicrophoneAccessResult.blocked,
      PermissionUiState.unavailable => MicrophoneAccessResult.unavailable,
      PermissionUiState.needsRequest => MicrophoneAccessResult.denied,
    };
    if (result != MicrophoneAccessResult.started) return result;

    _started = true;
    _estimator.reset();
    Stream<List<double>> stream;
    try {
      stream = _streamFactory();
    } catch (_) {
      _started = false;
      return MicrophoneAccessResult.unavailable;
    }
    _subscription = stream.listen(
      _onPcmBuffer,
      onError: (Object error, StackTrace _) {
        // Release the native recorder immediately and forward the exact error
        // so the controller can end the session with an actionable message
        // instead of waiting for the stream-stall watchdog.
        if (_started) unawaited(stop());
        if (!_controller.isClosed) _controller.addError(error);
      },
      cancelOnError: true,
    );
    return MicrophoneAccessResult.started;
  }

  void _onPcmBuffer(List<double> buffer) {
    if (!_started || _controller.isClosed) return;
    // Every short-lived buffer updates smoothing/quality state, but the
    // estimator allocates an estimate object only once per sampleInterval.
    final estimate = _estimator.estimate(
      buffer,
      emitInterval: NoiseThresholds.sampleInterval,
    );
    if (estimate != null) _controller.add(estimate);
  }

  @override
  Future<void> stop() async {
    _generation++;
    _started = false;
    _estimator.reset();
    final subscription = _subscription;
    _subscription = null;
    // Cancelling the EventChannel subscription stops native audio capture.
    await subscription?.cancel();
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _controller.close();
  }
}

class HeuristicHornDetector implements HornDetector {
  @override
  HornEvent? evaluate(NoiseReading reading) {
    // TODO(MIC-3): implement debounced spike/window heuristic.
    return null;
  }

  @override
  void reset() {}
}

NoiseMeterService createNoiseMeterService() => NoiseMeterServiceImpl();
