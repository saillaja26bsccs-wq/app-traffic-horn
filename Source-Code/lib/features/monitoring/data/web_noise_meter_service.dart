import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';

import '../domain/models/relative_noise_estimate.dart';
import '../domain/services/monitoring_services.dart';
import '../domain/services/relative_noise_estimator.dart';

@JS('HonkLessWeb.audio.start')
external JSPromise<JSString> _jsAudioStart(
  JSFunction onSamples,
  JSFunction onError,
);

@JS('HonkLessWeb.audio.stop')
external void _jsAudioStop();

/// Real browser/mobile-browser microphone adapter backed by
/// `navigator.mediaDevices.getUserMedia` + Web Audio `AnalyserNode` (in
/// `web/honkless_web_bridge.js`) and HonkLess's pure [RelativeNoiseEstimator].
///
/// Privacy & accuracy guarantees:
/// - Permission is requested ONLY inside [start], when the user explicitly
///   taps Start/Resume monitoring.
/// - Short-lived normalized PCM float samples in [-1, 1] are converted to
///   relative noise levels immediately on-device and discarded; no audio is
///   recorded, stored, uploaded or transcribed.
/// - Never fabricates or generates dummy/fake noise readings.
/// - [stop] immediately stops all MediaStream tracks and closes AudioContext.
class WebNoiseMeterService
    implements NoiseMeterService, NoiseMeterErrorReporter {
  WebNoiseMeterService({RelativeNoiseEstimator? estimator})
      : _estimator = estimator ?? RelativeNoiseEstimator();

  /// Emit slightly faster than 1 Hz on web so users see responsive live bars
  /// on mobile browsers while keeping smoothing identical (2 s EMA tau).
  static const Duration _webEmitInterval = Duration(milliseconds: 500);

  final RelativeNoiseEstimator _estimator;
  final StreamController<RelativeNoiseEstimate> _controller =
      StreamController<RelativeNoiseEstimate>.broadcast();

  bool _started = false;
  int _generation = 0;
  Future<MicrophoneAccessResult>? _pendingStart;
  String? _lastErrorMessage;

  @override
  Stream<RelativeNoiseEstimate> get readings => _controller.stream;

  @override
  String? get lastErrorMessage => _lastErrorMessage;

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
    _lastErrorMessage = null;
    _estimator.reset();

    try {
      final onSamples = ((JSArray<JSNumber> jsSamples) {
        if (!_started || generation != _generation || _controller.isClosed) {
          return;
        }
        final list = jsSamples.toDart;
        if (list.isEmpty) return;
        final samples = List<double>.generate(
          list.length,
          (i) => list[i].toDartDouble,
          growable: false,
        );
        final estimate = _estimator.estimate(
          samples,
          emitInterval: _webEmitInterval,
        );
        if (estimate != null && !_controller.isClosed) {
          _controller.add(estimate);
        }
      }).toJS;

      final onError = ((JSString code, JSString message) {
        if (generation != _generation) return;
        final msg = message.toDart;
        _lastErrorMessage = msg.isNotEmpty
            ? msg
            : 'Microphone capture stopped unexpectedly (${code.toDart}).';
        if (_started) {
          _started = false;
          _estimator.reset();
        }
        if (!_controller.isClosed) {
          _controller.addError(StateError(_lastErrorMessage!));
        }
      }).toJS;

      final rawResult = (await _jsAudioStart(onSamples, onError).toDart).toDart;
      final parsed = jsonDecode(rawResult) as Map<String, Object?>;

      // stop() may have run while the browser permission dialog was open.
      if (generation != _generation) {
        _safeJsStop();
        return MicrophoneAccessResult.denied;
      }

      if (parsed['ok'] == true) {
        _started = true;
        return MicrophoneAccessResult.started;
      }

      final code = parsed['code']?.toString() ?? 'error';
      final message = parsed['message']?.toString();
      _lastErrorMessage =
          (message != null && message.isNotEmpty) ? message : null;

      return switch (code) {
        'blocked' => MicrophoneAccessResult.blocked,
        'denied' || 'cancelled' => MicrophoneAccessResult.denied,
        'unavailable' || 'insecure' || 'busy' || _ =>
          MicrophoneAccessResult.unavailable,
      };
    } catch (error) {
      _started = false;
      _lastErrorMessage =
          'Could not initialize browser microphone capture: $error. '
          'Ensure HTTPS is used and try again.';
      return MicrophoneAccessResult.unavailable;
    }
  }

  void _safeJsStop() {
    try {
      _jsAudioStop();
    } catch (_) {}
  }

  @override
  Future<void> stop() async {
    _generation++;
    _started = false;
    _estimator.reset();
    _safeJsStop();
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _controller.close();
  }
}

NoiseMeterService createNoiseMeterService() => WebNoiseMeterService();
