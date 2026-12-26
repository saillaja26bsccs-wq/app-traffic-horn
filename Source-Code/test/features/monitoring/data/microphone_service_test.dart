import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/permissions/permission_service.dart';
import 'package:honkless/core/utils/db_calculator.dart';
import 'package:honkless/features/monitoring/data/noise_meter_service_impl.dart';
import 'package:honkless/features/monitoring/domain/models/noise_reading.dart';
import 'package:honkless/features/monitoring/domain/models/relative_noise_estimate.dart';
import 'package:honkless/features/monitoring/domain/services/monitoring_services.dart';
import 'package:permission_handler/permission_handler.dart';

class _FakePermissions extends PermissionService {
  _FakePermissions(this.status);

  final PermissionStatus status;
  final Completer<PermissionStatus> decision = Completer<PermissionStatus>();
  int requestCalls = 0;

  @override
  Future<PermissionStatus> requestMicrophone() async {
    requestCalls++;
    if (!decision.isCompleted) decision.complete(status);
    return decision.future;
  }
}

class _DelayedPermissions extends PermissionService {
  final decision = Completer<PermissionStatus>();

  @override
  Future<PermissionStatus> requestMicrophone() => decision.future;
}

class _PcmStreamHarness {
  final controller = StreamController<List<double>>();
  int opens = 0;
  int cancels = 0;

  _PcmStreamHarness() {
    controller.onCancel = () async => cancels++;
  }

  Stream<List<double>> open() {
    opens++;
    return controller.stream;
  }

  void emit(double amplitude) {
    controller.add(<double>[amplitude, -amplitude, amplitude * 0.5]);
  }

  Future<void> dispose() => controller.close();
}

void main() {
  test('permission is requested only at point of use, never on construction',
      () async {
    final permissions = _FakePermissions(PermissionStatus.denied);
    final harness = _PcmStreamHarness();
    final service = NoiseMeterServiceImpl(
      permissions: permissions,
      streamFactory: harness.open,
    );
    addTearDown(() async {
      await service.dispose();
      await harness.dispose();
    });

    expect(permissions.requestCalls, 0);
    expect(harness.opens, 0);
    expect(service.isCapturing, isFalse);

    final result = await service.start();
    expect(result, MicrophoneAccessResult.denied);
    expect(permissions.requestCalls, 1);
    expect(harness.opens, 0);
    expect(service.isCapturing, isFalse);
  });

  test('blocked and unavailable permissions never open the capture stream',
      () async {
    for (final entry in <MapEntry<PermissionStatus, MicrophoneAccessResult>>[
      MapEntry(PermissionStatus.permanentlyDenied,
          MicrophoneAccessResult.blocked),
      MapEntry(PermissionStatus.unknown, MicrophoneAccessResult.unavailable),
    ]) {
      final permissions = _FakePermissions(entry.key);
      final harness = _PcmStreamHarness();
      final service = NoiseMeterServiceImpl(
        permissions: permissions,
        streamFactory: harness.open,
      );
      addTearDown(() async {
        await service.dispose();
        await harness.dispose();
      });

      expect(await service.start(), entry.value);
      expect(harness.opens, 0);
      expect(service.isCapturing, isFalse);
    }
  });

  test('converts PCM buffers, smooths, emits 1 Hz and releases on stop',
      () async {
    final permissions = _FakePermissions(PermissionStatus.granted);
    final harness = _PcmStreamHarness();
    final service = NoiseMeterServiceImpl(
      permissions: permissions,
      streamFactory: harness.open,
    );
    addTearDown(() async {
      await service.dispose();
      await harness.dispose();
    });

    final emissions = <RelativeNoiseEstimate>[];
    final sub = service.readings.listen(emissions.add);
    addTearDown(sub.cancel);

    expect(await service.start(), MicrophoneAccessResult.started);
    expect(harness.opens, 1);
    expect(service.isCapturing, isTrue);
    expect(permissions.requestCalls, 1);

    // Rapid PCM buffers are smoothed by the estimator and throttled to 1 Hz.
    harness.emit(0.05);
    harness.emit(0.2);
    harness.emit(0.8);
    await Future<void>.delayed(Duration.zero);

    expect(emissions, hasLength(1));
    final estimate = emissions.single;
    expect(estimate.rmsAmplitude, closeTo(0.05 * math.sqrt(0.75), 1e-12));
    expect(
      estimate.smoothedLevel,
      closeTo(
        DbCalculator.amplitudeToRelativeLevel(estimate.rmsAmplitude),
        1e-9,
      ),
    );
    expect(estimate.timestamp.isUtc, isTrue);
    expect(estimate.band, NoiseBandX.fromDb(estimate.smoothedLevel));
    expect(estimate.toReading().isUserGenerated, isTrue);
    expect(
      estimate.limitations.contains(MeasurementLimitation.noCalibration),
      isTrue,
    );
    expect(estimate.confidence, MeasurementConfidence.limited);

    await service.stop();
    expect(harness.cancels, 1);
    expect(service.isCapturing, isFalse);

    harness.emit(0.5);
    await Future<void>.delayed(Duration.zero);
    expect(emissions, hasLength(1));

    // Stop is idempotent and resets the estimator for the next session.
    await service.stop();
    expect(harness.cancels, 1);
    expect(await service.start(), MicrophoneAccessResult.started);
    harness.emit(0.01);
    await Future<void>.delayed(Duration.zero);
    expect(emissions, hasLength(2));
    expect(emissions.last.bufferCount, 1);
    expect(
      emissions.last.limitations.contains(MeasurementLimitation.fewSamples),
      isTrue,
    );
  });

  test('rapid PCM buffers emit at most one estimate per sample interval',
      () async {
    final permissions = _FakePermissions(PermissionStatus.granted);
    final harness = _PcmStreamHarness();
    final service = NoiseMeterServiceImpl(
      permissions: permissions,
      streamFactory: harness.open,
    );
    addTearDown(() async {
      await service.dispose();
      await harness.dispose();
    });
    final emissions = <RelativeNoiseEstimate>[];
    final sub = service.readings.listen(emissions.add);
    addTearDown(sub.cancel);

    expect(await service.start(), MicrophoneAccessResult.started);
    // Simulates ~20 native audio frames arriving within one second.
    for (var i = 0; i < 20; i++) {
      harness.emit(0.1);
    }
    await Future<void>.delayed(Duration.zero);

    expect(emissions, hasLength(1));
    expect(emissions.single.bufferCount, 20);
  });

  test('plugin stream errors release the mic and forward the exact error',
      () async {
    final permissions = _FakePermissions(PermissionStatus.granted);
    final harness = _PcmStreamHarness();
    final service = NoiseMeterServiceImpl(
      permissions: permissions,
      streamFactory: harness.open,
    );
    addTearDown(() async {
      await service.dispose();
      await harness.dispose();
    });

    Object? forwardedError;
    final sub = service.readings.listen(
      (_) {},
      onError: (Object error) => forwardedError = error,
    );
    addTearDown(sub.cancel);

    expect(await service.start(), MicrophoneAccessResult.started);
    harness.controller.addError(StateError('microphone unavailable'));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(harness.cancels, 1);
    expect(service.isCapturing, isFalse);
    expect(forwardedError, isA<StateError>());
    expect(forwardedError.toString(), contains('microphone unavailable'));
  });

  test('stop during pending permission dialog never opens the mic', () async {
    final permissions = _DelayedPermissions();
    final harness = _PcmStreamHarness();
    final service = NoiseMeterServiceImpl(
      permissions: permissions,
      streamFactory: harness.open,
    );
    addTearDown(() async {
      await service.dispose();
      await harness.dispose();
    });

    final starting = service.start();
    await Future<void>.delayed(Duration.zero);
    expect(permissions.decision.isCompleted, isFalse);
    await service.stop();
    permissions.decision.complete(PermissionStatus.granted);

    expect(await starting, MicrophoneAccessResult.denied);
    expect(harness.opens, 0);
    expect(service.isCapturing, isFalse);
  });
}
