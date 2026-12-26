import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/app_strings.dart';
import 'package:honkless/core/permissions/permission_service.dart';
import 'package:honkless/features/location/data/default_area_cell_mapper.dart';
import 'package:honkless/features/location/domain/models/location_models.dart';
import 'package:honkless/features/location/domain/repositories/location_repository.dart';
import 'package:honkless/features/location/domain/services/location_tagging_service.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/monitoring/domain/repositories/noise_session_repository.dart';
import 'package:honkless/features/monitoring/domain/services/monitoring_services.dart';
import 'package:honkless/features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../fakes/fake_noise_meter_service.dart';

class _Permissions extends PermissionService {
  _Permissions(this.status);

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

class _LocationRepo implements LocationRepository {
  _LocationRepo({this.fix, this.serviceEnabled = true});

  final LocationPoint? fix;
  final bool serviceEnabled;
  int serviceChecks = 0;
  int fixCalls = 0;

  @override
  Future<bool> isServiceEnabled() async {
    serviceChecks++;
    return serviceEnabled;
  }

  @override
  Future<LocationPoint?> getCurrentLocation() async {
    fixCalls++;
    return fix;
  }
}

class _SlowLocationRepo implements LocationRepository {
  final pending = <Completer<LocationPoint?>>[];
  int serviceChecks = 0;

  @override
  Future<bool> isServiceEnabled() async {
    serviceChecks++;
    return true;
  }

  @override
  Future<LocationPoint?> getCurrentLocation() {
    final completer = Completer<LocationPoint?>();
    pending.add(completer);
    return completer.future;
  }

  void completeAll() {
    for (final completer in pending) {
      if (!completer.isCompleted) {
        completer.complete(
          LocationPoint(
            latitude: 28.6139,
            longitude: 77.2090,
            timestamp: DateTime.utc(2026, 12, 24),
          ),
        );
      }
    }
    pending.clear();
  }
}

class _FailingSessionRepository implements NoiseSessionRepository {
  @override
  Future<void> deleteAll() async {}

  @override
  Future<List<NoiseSession>> getRecentSessions({int limit = 50}) async => const [];

  @override
  Future<void> saveSession(NoiseSession session) async =>
      throw StateError('database is locked');
}

/// Waits a bounded number of event-loop turns for an async controller path to
/// become observable without depending on an exact microtask count.
Future<void> _waitFor(bool Function() condition) async {
  for (var i = 0; i < 20 && !condition(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

MonitoringController _controllerWithLocation({
  required NoiseMeterService meter,
  required NoiseSessionRepository sessions,
  required PermissionService permissions,
  required LocationRepository location,
}) =>
    MonitoringController(
      meter: meter,
      sessionRepository: sessions,
      locationTagger: LocationTaggingService(
        permissions: permissions,
        repository: location,
        mapper: const DefaultAreaCellMapper(),
      ),
    );

void main() {
  test('GPS services turned off shows actionable notice and saves untagged',
      () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final location = _LocationRepo(serviceEnabled: false);
    final controller = _controllerWithLocation(
      meter: meter,
      sessions: sessions,
      permissions: _Permissions(PermissionStatus.granted),
      location: location,
    );
    addTearDown(controller.dispose);
    controller.setLocationTaggingEnabled(true);

    await controller.start();
    meter.emit(58);
    await controller.stop();

    expect(location.fixCalls, 0);
    expect(
      controller.lastLocationTaggingOutcome,
      LocationTaggingOutcome.serviceDisabled,
    );
    expect(controller.locationTaggingNotice, contains('Turn on device location'));
    expect(controller.locationTaggingNotice, contains(AppStrings.locationTaggingSkipped));
    expect(sessions.sessions.single.areaCellId, isNull);
    expect(controller.hasActiveTasks, isFalse);
    expect(controller.isMicrophoneActive, isFalse);
  });

  test('no location fix shows actionable notice and never fabricates a cell',
      () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final location = _LocationRepo(fix: null);
    final controller = _controllerWithLocation(
      meter: meter,
      sessions: sessions,
      permissions: _Permissions(PermissionStatus.granted),
      location: location,
    );
    addTearDown(controller.dispose);
    controller.setLocationTaggingEnabled(true);

    await controller.start();
    meter.emit(62);
    await controller.stop();

    expect(location.fixCalls, 1);
    expect(controller.lastLocationTaggingOutcome, LocationTaggingOutcome.noFix);
    expect(controller.locationTaggingNotice, contains('no location fix'));
    expect(sessions.sessions.single.areaCellId, isNull);
    expect(controller.hasActiveTasks, isFalse);
  });

  test('interrupted session never starts a location lookup', () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final location = _LocationRepo(
      fix: LocationPoint(
        latitude: 28.6139,
        longitude: 77.2090,
        timestamp: DateTime.utc(2026, 12, 24),
      ),
    );
    final controller = _controllerWithLocation(
      meter: meter,
      sessions: sessions,
      permissions: _Permissions(PermissionStatus.granted),
      location: location,
    );
    addTearDown(controller.dispose);
    controller.setLocationTaggingEnabled(true);

    await controller.start();
    meter.emit(60);
    await controller.stop(reason: SessionEndReason.backgrounded);

    expect(location.serviceChecks, 0);
    expect(location.fixCalls, 0);
    expect(sessions.sessions.single.areaCellId, isNull);
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);
  });

  test('cancelling in-flight area tagging discards its late fix', () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final location = _SlowLocationRepo();
    final controller = _controllerWithLocation(
      meter: meter,
      sessions: sessions,
      permissions: _Permissions(PermissionStatus.granted),
      location: location,
    );
    addTearDown(controller.dispose);
    controller.setLocationTaggingEnabled(true);

    await controller.start();
    meter.emit(60);
    final stopping = controller.stop();
    await _waitFor(() => controller.isLocationTaggingInFlight);
    expect(controller.isLocationTaggingInFlight, isTrue);
    expect(location.pending, hasLength(1));

    controller.cancelLocationTagging(showNotice: true);
    location.completeAll();
    await stopping;

    expect(controller.locationTaggingNotice, contains('cancelled'));
    expect(sessions.sessions.single.areaCellId, isNull);
    expect(controller.hasActiveTasks, isFalse);
    expect(controller.isLocationTaggingInFlight, isFalse);
    expect(controller.isMicrophoneActive, isFalse);
  });

  test('turning off area tagging cancels a pending lookup', () async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final location = _SlowLocationRepo();
    final controller = _controllerWithLocation(
      meter: meter,
      sessions: sessions,
      permissions: _Permissions(PermissionStatus.granted),
      location: location,
    );
    addTearDown(controller.dispose);
    controller.setLocationTaggingEnabled(true);

    await controller.start();
    meter.emit(60);
    final stopping = controller.stop();
    await _waitFor(() => controller.isLocationTaggingInFlight);
    expect(controller.isLocationTaggingInFlight, isTrue);

    controller.setLocationTaggingEnabled(false);
    expect(controller.isLocationTaggingInFlight, isFalse);
    location.completeAll();
    await stopping;

    expect(sessions.sessions.single.areaCellId, isNull);
    expect(controller.hasActiveTasks, isFalse);
  });

  test('save failure reports exact error while microphone stays off', () async {
    final meter = FakeNoiseMeterService();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: _FailingSessionRepository(),
    );
    addTearDown(controller.dispose);

    await controller.start();
    meter.emit(64);
    await controller.stop();

    expect(controller.interruptionNotice, contains(AppStrings.sessionSaveFailed));
    expect(controller.interruptionNotice, contains('database is locked'));
    expect(controller.lastSession, isNull);
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);
    expect(meter.stopCalls, meter.startCalls);
  });

  test('blocked microphone on start reports actionable denial with no capture',
      () async {
    final meter = FakeNoiseMeterService(
      accessResult: MicrophoneAccessResult.blocked,
    );
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
    );
    addTearDown(controller.dispose);

    expect(await controller.start(), MicrophoneAccessResult.blocked);
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);
    expect(meter.startCalls, 0);
    expect(sessions.sessions, isEmpty);
  });
}
