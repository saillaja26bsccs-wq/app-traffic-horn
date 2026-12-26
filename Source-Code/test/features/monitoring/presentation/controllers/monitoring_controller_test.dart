import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/permissions/permission_service.dart';
import 'package:honkless/features/location/data/default_area_cell_mapper.dart';
import 'package:honkless/features/location/domain/models/location_models.dart';
import 'package:honkless/features/location/domain/repositories/location_repository.dart';
import 'package:honkless/features/location/domain/services/location_tagging_service.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/monitoring/domain/models/relative_noise_estimate.dart';
import 'package:honkless/features/monitoring/domain/services/monitoring_services.dart';
import 'package:honkless/features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../fakes/fake_noise_meter_service.dart';

void main() {
  test('start, pause, resume and stop manage meter lifecycle and estimates',
      () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
    );
    addTearDown(controller.dispose);

    expect(controller.status, MonitoringStatus.idle);
    expect(controller.trend, isEmpty);

    await controller.start();
    expect(controller.status, MonitoringStatus.running);
    expect(controller.isMonitoring, isTrue);
    expect(meter.startCalls, 1);

    meter.emit(50);
    meter.emit(70);
    meter.emit(90);
    await Future<void>.delayed(Duration.zero);

    expect(controller.sampleCount, 3);
    expect(controller.currentDb, 90);
    expect(controller.averageDb, closeTo(70, 0.001));
    expect(controller.peakDb, 90);
    expect(controller.trend, [50, 70, 90]);

    await controller.pause();
    expect(controller.status, MonitoringStatus.paused);
    expect(meter.stopCalls, 1);
    meter.emit(110); // ignored while paused
    await Future<void>.delayed(Duration.zero);
    expect(controller.sampleCount, 3);

    await controller.resume();
    expect(controller.status, MonitoringStatus.running);
    expect(meter.startCalls, 2);
    meter.emit(60);
    await Future<void>.delayed(Duration.zero);
    expect(controller.trend, [50, 70, 90, 60]);

    await controller.stop();
    expect(controller.status, MonitoringStatus.idle);
    expect(meter.stopCalls, 2);
    expect(sessions.sessions, hasLength(1));
    final saved = sessions.sessions.single;
    expect(saved.sampleCount, 4);
    expect(saved.averageDb, closeTo(67.5, 0.001));
    expect(saved.peakDb, 90);
    expect(saved.areaCellId, isNull);
    expect(controller.trend, isEmpty);
    expect(controller.currentDb, 0);
  });

  test('trend is bounded to the most recent 60 samples', () async {
    final meter = FakeNoiseMeterService();
    final controller = MonitoringController(meter: meter);
    addTearDown(controller.dispose);

    await controller.start();
    for (var i = 0; i < 75; i++) {
      meter.emit(40 + i.toDouble());
    }
    await Future<void>.delayed(Duration.zero);

    expect(controller.sampleCount, 75);
    expect(controller.trend, hasLength(MonitoringController.maxTrendSamples));
    expect(controller.trend.first, 55);
    expect(controller.trend.last, 114);
    expect(controller.averageDb, closeTo(77, 0.001));

    await controller.stop();
  });

  test('propagates confidence and limitations, then clears them on stop',
      () async {
    final meter = FakeNoiseMeterService();
    final controller = MonitoringController(meter: meter);
    addTearDown(controller.dispose);

    expect(controller.confidence, isNull);
    expect(controller.limitations, isEmpty);

    await controller.start();
    meter.emit(
      62,
      confidence: MeasurementConfidence.limited,
      limitations: const {
        MeasurementLimitation.noCalibration,
        MeasurementLimitation.fewSamples,
      },
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.confidence, MeasurementConfidence.limited);
    expect(controller.limitations, contains(MeasurementLimitation.fewSamples));

    meter.emit(
      64,
      confidence: MeasurementConfidence.good,
      limitations: const {MeasurementLimitation.noCalibration},
    );
    await Future<void>.delayed(Duration.zero);
    expect(controller.confidence, MeasurementConfidence.good);
    expect(controller.limitations, <MeasurementLimitation>{
      MeasurementLimitation.noCalibration,
    });

    await controller.stop();
    expect(controller.confidence, isNull);
    expect(controller.limitations, isEmpty);
  });

  test('denied permission leaves meter closed and saves no session', () async {
    final meter = FakeNoiseMeterService(
      accessResult: MicrophoneAccessResult.denied,
    );
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
    );
    addTearDown(controller.dispose);

    final result = await controller.start();
    expect(result, MicrophoneAccessResult.denied);
    expect(controller.status, MonitoringStatus.idle);
    expect(controller.hasActiveTasks, isFalse);
    expect(meter.startCalls, 0);
    expect(sessions.sessions, isEmpty);
  });

  test('stop while permission is pending releases the late-opened meter',
      () async {
    final meter = _DelayedStartMeter();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
    );
    addTearDown(controller.dispose);

    final starting = controller.start();
    await meter.waitUntilPermissionRequested();
    await controller.stop();
    meter.completePermission(MicrophoneAccessResult.started);
    await starting;
    await Future<void>.delayed(Duration.zero);

    expect(controller.status, MonitoringStatus.idle);
    expect(controller.hasActiveTasks, isFalse);
    expect(meter.startCalls, 1);
    expect(meter.stopCalls, 1);
    expect(sessions.sessions, isEmpty);
  });

  test('records real UTC timestamps, active duration and pauses', () async {
    final clock = _ManualClock(DateTime.utc(2026, 12, 23, 10, 0, 0));
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
      clock: clock.call,
    );
    addTearDown(controller.dispose);

    await controller.start();
    expect(controller.startedAt, clock.now);
    meter.emit(60);

    clock.advance(const Duration(minutes: 3));
    await controller.pause();
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.interruptionNotice, isNull);

    clock.advance(const Duration(minutes: 2));
    await controller.resume();
    meter.emit(80);

    clock.advance(const Duration(minutes: 4));
    await controller.stop();
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);
    expect(meter.startCalls, meter.stopCalls);

    final saved = sessions.sessions.single;
    expect(saved.startedAt, DateTime.utc(2026, 12, 23, 10, 0, 0));
    expect(saved.endedAt, DateTime.utc(2026, 12, 23, 10, 9, 0));
    expect(saved.duration, const Duration(minutes: 9));
    expect(saved.activeDuration, const Duration(minutes: 7));
    expect(saved.pauseCount, 1);
    expect(saved.endReason, SessionEndReason.userStopped);
    expect(saved.isValid, isTrue);
    expect(saved.averageDb, closeTo(70, 0.001));
    expect(saved.peakDb, 80);
    expect(NoiseSession.fromMap(saved.toMap()).activeDuration,
        const Duration(minutes: 7));
    expect(controller.lastSession?.id, saved.id);
    expect(controller.lastEndReason, SessionEndReason.userStopped);
    expect(controller.interruptionNotice, isNull);
  });

  test('concurrent starts and repeated interruption stops save one session',
      () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
    );
    addTearDown(controller.dispose);

    final starts = await Future.wait(<Future<MicrophoneAccessResult>>[
      controller.start(),
      controller.start(),
      controller.start(),
    ]);
    expect(starts, everyItem(MicrophoneAccessResult.started));
    expect(meter.startCalls, 1);
    meter.emit(64);
    await Future<void>.delayed(Duration.zero);

    await Future.wait(<Future<void>>[
      controller.stop(reason: SessionEndReason.backgrounded),
      controller.stop(reason: SessionEndReason.navigation),
      controller.stop(),
      controller.stop(reason: SessionEndReason.streamError),
    ]);

    expect(sessions.sessions, hasLength(1));
    expect(sessions.sessions.single.endReason, SessionEndReason.backgrounded);
    expect(controller.lastEndReason, SessionEndReason.backgrounded);
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);
    expect(meter.stopCalls, meter.startCalls);

    // A subsequent session has a distinct ID and saves independently.
    await controller.start();
    meter.emit(72);
    await Future<void>.delayed(Duration.zero);
    await controller.stop();
    expect(sessions.sessions, hasLength(2));
    expect(sessions.sessions[0].id, isNot(sessions.sessions[1].id));
    expect(meter.stopCalls, meter.startCalls);
    expect(controller.isMicrophoneActive, isFalse);
  });

  test('stream error ends and saves the session once, releasing the mic',
      () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
    );
    addTearDown(controller.dispose);

    await controller.start();
    meter.emit(58);
    meter.emitError(StateError('audio focus lost'));
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(controller.status, MonitoringStatus.idle);
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);
    expect(controller.lastEndReason, SessionEndReason.streamError);
    expect(controller.interruptionNotice, contains('Microphone is off'));
    expect(sessions.sessions, hasLength(1));
    expect(sessions.sessions.single.endReason, SessionEndReason.streamError);
    expect(meter.stopCalls, meter.startCalls);
  });

  test('stalled microphone watchdog interrupts and releases the mic',
      () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
      streamStallTimeout: const Duration(milliseconds: 30),
    );
    addTearDown(controller.dispose);

    await controller.start();
    meter.emit(62);
    await Future<void>.delayed(const Duration(milliseconds: 80));

    expect(controller.status, MonitoringStatus.idle);
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);
    expect(controller.lastEndReason, SessionEndReason.streamStalled);
    expect(sessions.sessions, hasLength(1));
    expect(sessions.sessions.single.endReason, SessionEndReason.streamStalled);
    expect(meter.stopCalls, meter.startCalls);
  });

  test('revoked permission on resume finalizes the session once', () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
    );
    addTearDown(controller.dispose);

    await controller.start();
    meter.emit(66);
    await controller.pause();
    meter.accessResult = MicrophoneAccessResult.blocked;

    expect(await controller.resume(), MicrophoneAccessResult.blocked);
    expect(controller.status, MonitoringStatus.idle);
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);
    expect(controller.lastEndReason, SessionEndReason.permissionRevoked);
    expect(controller.interruptionNotice, contains('device settings'));
    expect(sessions.sessions, hasLength(1));
    expect(
      sessions.sessions.single.endReason,
      SessionEndReason.permissionRevoked,
    );
    expect(meter.stopCalls, meter.startCalls);
  });

  test('excessive pauses mark the session invalid under the interruption cap',
      () async {
    final clock = _ManualClock(DateTime.utc(2026, 12, 23, 10, 0, 0));
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
      clock: clock.call,
    );
    addTearDown(controller.dispose);

    await controller.start();
    meter.emit(60);
    clock.advance(const Duration(minutes: 3));
    await controller.pause();
    clock.advance(const Duration(minutes: 5));
    await controller.resume();
    meter.emit(60);
    clock.advance(const Duration(minutes: 3));
    await controller.stop();

    final saved = sessions.sessions.single;
    expect(saved.activeDuration, const Duration(minutes: 6));
    expect(saved.duration, const Duration(minutes: 11));
    expect(saved.isValid, isFalse);
  });

  test('coarse area is tagged once at completion, never during measurement',
      () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final permissions = _ControllerFakePermissions(PermissionStatus.granted);
    final location = _ControllerFakeLocationRepository(
      fix: LocationPoint(
        latitude: 28.6139,
        longitude: 77.2090,
        timestamp: DateTime.utc(2026, 12, 23, 10, 0),
      ),
    );
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
      locationTagger: LocationTaggingService(
        permissions: permissions,
        repository: location,
        mapper: const DefaultAreaCellMapper(),
      ),
    );
    addTearDown(controller.dispose);

    // Opt-in is required: no tagger calls while disabled.
    expect(controller.locationTaggingEnabled, isFalse);
    await controller.start();
    controller.setLocationTaggingEnabled(true);
    meter.emit(60);
    await controller.pause();
    await controller.resume();
    meter.emit(70);
    expect(location.fixCalls, 0);
    expect(location.serviceChecks, 0);
    expect(permissions.requestCalls, 0);

    await controller.stop();
    expect(location.fixCalls, 1);
    expect(location.serviceChecks, 1);
    expect(permissions.requestCalls, 0);
    expect(controller.lastLocationTaggingOutcome, LocationTaggingOutcome.tagged);
    expect(sessions.sessions.single.areaCellId, '28.62_77.20');
    expect(controller.lastSession?.areaCellId, '28.62_77.20');
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);
  });

  test('denied or blocked location leaves completed session untagged',
      () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final permissions = _ControllerFakePermissions(PermissionStatus.denied);
    final location = _ControllerFakeLocationRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
      locationTagger: LocationTaggingService(
        permissions: permissions,
        repository: location,
        mapper: const DefaultAreaCellMapper(),
      ),
    );
    addTearDown(controller.dispose);
    controller.setLocationTaggingEnabled(true);

    await controller.start();
    meter.emit(64);
    await controller.stop();

    expect(sessions.sessions.single.areaCellId, isNull);
    expect(location.fixCalls, 0);
    expect(permissions.requestCalls, 0);
    expect(
      controller.lastLocationTaggingOutcome,
      LocationTaggingOutcome.permissionNotGranted,
    );
    expect(controller.hasActiveTasks, isFalse);
    expect(meter.stopCalls, meter.startCalls);
  });
}

class _ControllerFakePermissions extends PermissionService {
  _ControllerFakePermissions(this.status);

  final PermissionStatus status;
  int requestCalls = 0;

  @override
  Future<PermissionStatus> locationStatus() async => status;

  @override
  Future<PermissionStatus> requestLocation() async {
    requestCalls++;
    return status;
  }
}

class _ControllerFakeLocationRepository implements LocationRepository {
  _ControllerFakeLocationRepository({this.fix});

  final LocationPoint? fix;
  int serviceChecks = 0;
  int fixCalls = 0;

  @override
  Future<bool> isServiceEnabled() async {
    serviceChecks++;
    return true;
  }

  @override
  Future<LocationPoint?> getCurrentLocation() async {
    fixCalls++;
    return fix;
  }
}

class _ManualClock {
  _ManualClock(this.now);

  DateTime now;

  DateTime call() => now;

  void advance(Duration delta) => now = now.add(delta);
}

/// Meter whose start() awaits a permission decision after navigation begins.
class _DelayedStartMeter implements NoiseMeterService {
  final _permissionRequested = Completer<void>();
  final _decision = Completer<MicrophoneAccessResult>();
  final _controller = StreamController<RelativeNoiseEstimate>.broadcast();

  int startCalls = 0;
  int stopCalls = 0;

  Future<void> waitUntilPermissionRequested() => _permissionRequested.future;

  void completePermission(MicrophoneAccessResult result) {
    if (!_decision.isCompleted) _decision.complete(result);
  }

  @override
  Stream<RelativeNoiseEstimate> get readings => _controller.stream;

  @override
  Future<MicrophoneAccessResult> start() async {
    startCalls++;
    if (!_permissionRequested.isCompleted) _permissionRequested.complete();
    return _decision.future;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> dispose() async => _controller.close();
}
