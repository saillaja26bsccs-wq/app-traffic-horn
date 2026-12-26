import 'dart:async';

import '../../../core/permissions/permission_service.dart';
import '../domain/models/relative_noise_estimate.dart';
import '../domain/services/monitoring_services.dart';

/// Chrome/web preview stub: real microphone amplitude is unavailable.
/// Requests permission at the point of use via the shared boundary and reports
/// [MicrophoneAccessResult.unavailable] without fabricating noise readings.
class WebNoiseMeterService implements NoiseMeterService {
  WebNoiseMeterService({PermissionService? permissions})
      : _permissions = permissions ?? const PermissionService();

  final PermissionService _permissions;
  final StreamController<RelativeNoiseEstimate> _controller =
      StreamController<RelativeNoiseEstimate>.broadcast();

  @override
  Stream<RelativeNoiseEstimate> get readings => _controller.stream;

  @override
  Future<MicrophoneAccessResult> start() async {
    final status = await _permissions.requestMicrophone();
    return switch (status.uiState) {
      PermissionUiState.blocked => MicrophoneAccessResult.blocked,
      PermissionUiState.needsRequest => MicrophoneAccessResult.denied,
      PermissionUiState.granted || PermissionUiState.unavailable =>
        MicrophoneAccessResult.unavailable,
    };
  }

  @override
  Future<void> stop() async {}

  @override
  Future<void> dispose() async => _controller.close();
}

NoiseMeterService createNoiseMeterService() => WebNoiseMeterService();
