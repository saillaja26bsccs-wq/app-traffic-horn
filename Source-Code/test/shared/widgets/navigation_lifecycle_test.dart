import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/permissions/permission_service.dart';
import 'package:honkless/core/services/app_dependencies.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/location/domain/models/location_models.dart';
import 'package:honkless/features/location/domain/repositories/location_repository.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'package:honkless/features/rewards/presentation/controllers/rewards_controller.dart';
import 'package:honkless/features/settings_privacy/domain/models/privacy_models.dart';
import 'package:honkless/features/settings_privacy/presentation/controllers/settings_controller.dart';
import 'package:honkless/shared/widgets/app_shell.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../features/monitoring/fakes/fake_noise_meter_service.dart';

class _AllGrantedPermissions extends PermissionService {
  const _AllGrantedPermissions();

  @override
  Future<PermissionSnapshot> snapshot() async =>
      const PermissionSnapshot(
        microphone: PermissionStatus.granted,
        location: PermissionStatus.granted,
      );

  @override
  Future<PermissionStatus> requestMicrophone() async => PermissionStatus.granted;

  @override
  Future<PermissionStatus> requestLocation() async => PermissionStatus.granted;

  @override
  Future<PermissionStatus> locationStatus() async => PermissionStatus.granted;
}

class _SlowLocationRepository implements LocationRepository {
  final _pending = <Completer<LocationPoint?>>[];

  int inFlight => _pending.length;

  @override
  Future<bool> isServiceEnabled() async => true;

  @override
  Future<LocationPoint?> getCurrentLocation() {
    final completer = Completer<LocationPoint?>();
    _pending.add(completer);
    return completer.future;
  }

  void completeAll() {
    for (final completer in _pending) {
      if (!completer.isCompleted) {
        completer.complete(
          LocationPoint(
            latitude: 28.6139,
            longitude: 77.2090,
            timestamp: DateTime(2026, 1, 1),
          ),
        );
      }
    }
    _pending.clear();
  }
}

Widget _shell({
  required MonitoringController controller,
  required PermissionService permissions,
}) =>
    MultiProvider(
      providers: [
        Provider<AppDependencies>.value(
          value: AppDependencies(database: InMemoryLocalDatabase()),
        ),
        ChangeNotifierProvider<MonitoringController>.value(value: controller),
        ChangeNotifierProvider(create: (_) => RewardsController()),
        ChangeNotifierProvider(
          create: (_) => SettingsController(
            initialConsent: const PrivacyConsent(
              onboardingCompleted: true,
              locationDeclined: true,
            ),
          ),
        ),
      ],
      child: MaterialApp(
        home: AppShell(permissionService: permissions),
      ),
    );

Future<void> _startMonitoring(WidgetTester tester) async {
  await tester.tap(find.text('Measure noise'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Start monitoring'));
  await tester.pump(const Duration(milliseconds: 50));
}

void main() {
  testWidgets('Android back from Measure stops microphone and timer',
      (tester) async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _shell(
        controller: controller,
        permissions: const _AllGrantedPermissions(),
      ),
    );
    await tester.pumpAndSettle();

    await _startMonitoring(tester);
    meter.emit(64);
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.hasActiveTasks, isTrue);
    expect(meter.startCalls, 1);
    expect(meter.stopCalls, 0);

    // Simulate the Android system back button.
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Welcome to HonkLess'), findsOneWidget);
    expect(controller.status, MonitoringStatus.idle);
    expect(controller.hasActiveTasks, isFalse);
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.lastEndReason, SessionEndReason.navigation);
    expect(meter.startCalls, meter.stopCalls);
    expect(sessions.sessions, hasLength(1));
  });

  testWidgets('bottom navigation and Home action stop active measurement',
      (tester) async {
    final meter = FakeNoiseMeterService();
    final controller = MonitoringController(meter: meter);
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _shell(
        controller: controller,
        permissions: const _AllGrantedPermissions(),
      ),
    );
    await tester.pumpAndSettle();

    await _startMonitoring(tester);
    expect(controller.hasActiveTasks, isTrue);

    await tester.tap(find.byTooltip('Go to home'));
    await tester.pumpAndSettle();
    expect(controller.hasActiveTasks, isFalse);
    expect(meter.startCalls, meter.stopCalls);

    // Start again and leave via primary navigation (navigation bar in default
    // 800x600 test viewport; rail calls the same AppShell handler).
    await tester.tap(find.byTooltip('Go to home'));
    await tester.pumpAndSettle();
    await _startMonitoring(tester);
    await tester.tap(find.text('Rewards'));
    await tester.pumpAndSettle();
    expect(controller.hasActiveTasks, isFalse);
    expect(meter.startCalls, meter.stopCalls);
  });

  testWidgets('back cancels coarse area lookup and leaves no location tasks',
      (tester) async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final location = _SlowLocationRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
      locationRepository: location,
      permissions: const _AllGrantedPermissions(),
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      _shell(
        controller: controller,
        permissions: const _AllGrantedPermissions(),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Enable location'));
    await tester.pumpAndSettle();
    expect(controller.locationTaggingEnabled, isTrue);

    await _startMonitoring(tester);
    meter.emit(64);
    await tester.pump(const Duration(milliseconds: 50));
    // No location access while measuring.
    expect(location.inFlight, 0);
    expect(meter.startCalls, 1);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Welcome to HonkLess'), findsOneWidget);
    expect(controller.isMicrophoneActive, isFalse);
    // Navigation never starts a location lookup, and any pending one is
    // cancelled: no location processing silently continues after leaving.
    expect(location.inFlight, 0);
    expect(controller.hasActiveTasks, isFalse);

    location.completeAll();
    await tester.pumpAndSettle();

    expect(location.inFlight, 0);
    expect(controller.hasActiveTasks, isFalse);
    expect(meter.startCalls, 1);
    expect(meter.stopCalls, 1);
    expect(sessions.sessions, hasLength(1));
    expect(sessions.sessions.single.areaCellId, isNull);
  });
}
