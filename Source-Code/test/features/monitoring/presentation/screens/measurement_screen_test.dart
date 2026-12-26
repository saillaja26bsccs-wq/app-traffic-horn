import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/app_spacing.dart';
import 'package:honkless/core/constants/app_strings.dart';
import 'package:honkless/core/permissions/permission_service.dart';
import 'package:honkless/features/location/domain/models/location_models.dart';
import 'package:honkless/features/location/domain/repositories/location_repository.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/monitoring/domain/services/monitoring_services.dart';
import 'package:honkless/features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'package:honkless/features/monitoring/presentation/screens/monitoring_screen.dart';
import 'package:honkless/features/settings_privacy/presentation/controllers/settings_controller.dart';
import 'package:honkless/shared/widgets/sample_trend_chart.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../../fakes/fake_noise_meter_service.dart';

class _GrantedPermissions extends PermissionService {
  const _GrantedPermissions();

  @override
  Future<PermissionSnapshot> snapshot() async =>
      const PermissionSnapshot(
        microphone: PermissionStatus.granted,
        location: PermissionStatus.denied,
      );

  @override
  Future<PermissionStatus> requestMicrophone() async =>
      PermissionStatus.granted;

  @override
  Future<PermissionStatus> requestLocation() async => PermissionStatus.denied;
}

Widget _wrap(MonitoringController controller) => MaterialApp(
      home: MultiProvider(
        providers: [
          ChangeNotifierProvider<MonitoringController>.value(
            value: controller,
          ),
          ChangeNotifierProvider(create: (_) => SettingsController()),
        ],
        child: const MonitoringScreen(
          permissionService: _GrantedPermissions(),
        ),
      ),
    );

void main() {
  testWidgets('measurement screen shows estimate caveat and controls lifecycle',
      (tester) async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.measurementEstimateLabel), findsOneWidget);
    expect(
      find.textContaining('varies by phone and environment'),
      findsWidgets,
    );
    expect(find.text('Start monitoring'), findsOneWidget);
    expect(find.text('Pause'), findsNothing);
    expect(find.text('Stop'), findsNothing);
    expect(find.text('Microphone inactive'), findsOneWidget);
    expect(find.text('Area tagging off'), findsOneWidget);
    expect(find.text('Enable location'), findsOneWidget);
    expect(find.byType(SampleTrendChart), findsNothing);

    // Start: mic becomes active, trend and controls appear.
    await tester.tap(find.text('Start monitoring'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.status, MonitoringStatus.running);
    expect(controller.isMicrophoneActive, isTrue);
    expect(find.text('Microphone active'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    expect(find.text('Live sample trend'), findsOneWidget);
    expect(find.byType(SampleTrendChart), findsOneWidget);
    expect(find.bySemanticsLabel(contains('Live sample trend:')), findsWidgets);

    // >=48 dp touch targets for Pause and Stop.
    for (final label in ['Pause', 'Stop']) {
      final buttonSize = tester.getSize(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(ButtonStyleButton),
        ),
      );
      expect(
        buttonSize.height,
        greaterThanOrEqualTo(AppSpacing.minTouchTarget),
      );
    }

    meter.emit(52);
    meter.emit(78);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('78.0 dB rel.'), findsOneWidget);
    expect(
      find.bySemanticsLabel(
        contains('Relative noise level (uncalibrated) 78.0 dB relative'),
      ),
      findsOneWidget,
    );
    expect(find.text('Moderate confidence'), findsOneWidget);
    expect(find.text('Reading limitations'), findsOneWidget);
    expect(
      find.textContaining('no calibrated or certified dB SPL'),
      findsOneWidget,
    );
    expect(find.text('How this estimate is calculated'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    expect(find.text('00:02'), findsWidgets);

    // Pause freezes sampling and trend and releases the microphone.
    await tester.tap(find.text('Pause'));
    await tester.pump(const Duration(milliseconds: 50));
    expect(controller.status, MonitoringStatus.paused);
    expect(controller.isMicrophoneActive, isFalse);
    expect(find.text('Microphone inactive'), findsOneWidget);
    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Stop'), findsOneWidget);
    expect(find.text('Paused sample trend'), findsOneWidget);
    meter.emit(110);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('78.0 dB rel.'), findsOneWidget);

    // Resume continues sampling.
    await tester.tap(find.text('Resume'));
    await tester.pump(const Duration(milliseconds: 50));
    meter.emit(60);
    await tester.pump(const Duration(milliseconds: 50));
    expect(find.text('60.0 dB rel.'), findsOneWidget);
    expect(find.text('Live sample trend'), findsOneWidget);

    // Stop turns off the microphone, hides the trend and saves one session.
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(controller.status, MonitoringStatus.idle);
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);
    expect(find.text('Start monitoring'), findsOneWidget);
    expect(find.text('Microphone inactive'), findsOneWidget);
    expect(find.byType(SampleTrendChart), findsNothing);
    expect(find.text('Last saved session'), findsOneWidget);
    expect(sessions.sessions, hasLength(1));
    expect(meter.startCalls, 2);
    expect(meter.stopCalls, 2);

    // Starting and stopping again creates a second distinct summary, not a
    // duplicate of the first.
    await tester.tap(find.text('Start monitoring'));
    await tester.pump(const Duration(milliseconds: 50));
    meter.emit(55);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(sessions.sessions, hasLength(2));
    expect(sessions.sessions[0].id, isNot(sessions.sessions[1].id));
    expect(controller.isMicrophoneActive, isFalse);
    expect(meter.stopCalls, meter.startCalls);
  });

  testWidgets('interruption notice explains why a session ended',
      (tester) async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(_wrap(controller));
    await tester.pumpAndSettle();

    await controller.start();
    meter.emit(72);
    await tester.pump(const Duration(milliseconds: 50));
    await controller.stop(reason: SessionEndReason.backgrounded);
    await tester.pumpAndSettle();

    expect(find.text('Session ended early or failed to save'), findsOneWidget);
    expect(find.textContaining('App backgrounded'), findsWidgets);
    expect(find.text('Last saved session'), findsOneWidget);
    expect(controller.isMicrophoneActive, isFalse);

    await tester.tap(find.text('Dismiss'));
    await tester.pumpAndSettle();
    expect(find.text('Session ended early or failed to save'), findsNothing);
  });

  testWidgets('optional location tags completed summaries only and can be turned off',
      (tester) async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final location = _CountingLocationRepository();
    final permissions = _LocationGrantedPermissions();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
      locationRepository: location,
      permissions: permissions,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<MonitoringController>.value(
              value: controller,
            ),
            ChangeNotifierProvider(create: (_) => SettingsController()),
          ],
          child: MonitoringScreen(permissionService: permissions),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(permissions.requestCalls, 0);
    expect(find.text('Area tagging off'), findsOneWidget);

    await tester.tap(find.text('Enable location'));
    await tester.pumpAndSettle();
    expect(permissions.requestCalls, 1);
    expect(controller.locationTaggingEnabled, isTrue);
    expect(find.text('Area tagging on'), findsOneWidget);
    expect(find.text('Turn off area tag'), findsOneWidget);

    await tester.tap(find.text('Start monitoring'));
    await tester.pump(const Duration(milliseconds: 50));
    meter.emit(60);
    await tester.pump(const Duration(milliseconds: 50));
    expect(location.fixCalls, 0);

    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(location.fixCalls, 1);
    expect(sessions.sessions.single.areaCellId, '28.62_77.20');
    expect(find.textContaining('Cell 28.62_77.20'), findsWidgets);

    await tester.tap(find.text('Turn off area tag'));
    await tester.pumpAndSettle();
    expect(find.text('Area tagging off'), findsOneWidget);

    await tester.tap(find.text('Start monitoring'));
    await tester.pump(const Duration(milliseconds: 50));
    meter.emit(55);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(location.fixCalls, 1);
    expect(sessions.sessions, hasLength(2));
    expect(sessions.sessions.last.areaCellId, isNull);
    expect(controller.isMicrophoneActive, isFalse);
  });

  testWidgets('denied microphone and location show actionable guidance',
      (tester) async {
    final meter = FakeNoiseMeterService(
      accessResult: MicrophoneAccessResult.denied,
    );
    final controller = MonitoringController(meter: meter);
    addTearDown(controller.dispose);
    final permissions = _DeniedPermissions();

    await tester.pumpWidget(
      MaterialApp(
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<MonitoringController>.value(
              value: controller,
            ),
            ChangeNotifierProvider(create: (_) => SettingsController()),
          ],
          child: MonitoringScreen(permissionService: permissions),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start monitoring'));
    await tester.pumpAndSettle();
    expect(find.textContaining(AppStrings.microphoneDenied), findsOneWidget);
    expect(controller.isMicrophoneActive, isFalse);
    expect(controller.hasActiveTasks, isFalse);

    await tester.tap(find.text('Enable location'));
    await tester.pumpAndSettle();
    expect(find.textContaining(AppStrings.locationDenied), findsOneWidget);
    expect(controller.locationTaggingEnabled, isFalse);
    expect(permissions.requestCalls, 1);
  });

  testWidgets('GPS-off notice and cancel-area-tag action are shown',
      (tester) async {
    final meter = FakeNoiseMeterService();
    final sessions = RecordingSessionRepository();
    final permissions = _LocationGrantedPermissions();
    final controller = MonitoringController(
      meter: meter,
      sessionRepository: sessions,
      locationRepository: _GpsOffLocationRepository(),
      permissions: permissions,
    );
    addTearDown(controller.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<MonitoringController>.value(
              value: controller,
            ),
            ChangeNotifierProvider(create: (_) => SettingsController()),
          ],
          child: MonitoringScreen(permissionService: permissions),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Enable location'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start monitoring'));
    await tester.pump(const Duration(milliseconds: 50));
    meter.emit(60);
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();

    expect(
      find.textContaining(AppStrings.locationServicesOff),
      findsOneWidget,
    );
    expect(
      find.textContaining(AppStrings.locationTaggingSkipped),
      findsOneWidget,
    );
    expect(controller.hasActiveTasks, isFalse);
    expect(sessions.sessions.single.areaCellId, isNull);

    await tester.tap(find.text('Dismiss').last);
    await tester.pumpAndSettle();
    expect(find.textContaining(AppStrings.locationServicesOff), findsNothing);
  });
}

class _DeniedPermissions extends PermissionService {
  _DeniedPermissions();

  int requestCalls = 0;

  @override
  Future<PermissionSnapshot> snapshot() async =>
      const PermissionSnapshot(
        microphone: PermissionStatus.denied,
        location: PermissionStatus.denied,
      );

  @override
  Future<PermissionStatus> requestMicrophone() async => PermissionStatus.denied;

  @override
  Future<PermissionStatus> requestLocation() async {
    requestCalls++;
    return PermissionStatus.denied;
  }
}

class _GpsOffLocationRepository implements LocationRepository {
  @override
  Future<bool> isServiceEnabled() async => false;

  @override
  Future<LocationPoint?> getCurrentLocation() async => null;
}

class _LocationGrantedPermissions extends PermissionService {
  _LocationGrantedPermissions();

  int requestCalls = 0;
  bool locationGranted = false;

  @override
  Future<PermissionSnapshot> snapshot() async => PermissionSnapshot(
        microphone: PermissionStatus.granted,
        location:
            locationGranted ? PermissionStatus.granted : PermissionStatus.denied,
      );

  @override
  Future<PermissionStatus> requestMicrophone() async =>
      PermissionStatus.granted;

  @override
  Future<PermissionStatus> requestLocation() async {
    requestCalls++;
    locationGranted = true;
    return PermissionStatus.granted;
  }

  @override
  Future<PermissionStatus> locationStatus() async =>
      locationGranted ? PermissionStatus.granted : PermissionStatus.denied;
}

class _CountingLocationRepository implements LocationRepository {
  int fixCalls = 0;

  @override
  Future<bool> isServiceEnabled() async => true;

  @override
  Future<LocationPoint?> getCurrentLocation() async {
    fixCalls++;
    return LocationPoint(
      latitude: 28.6139,
      longitude: 77.2090,
      timestamp: DateTime.utc(2026, 12, 23, 10, 0),
    );
  }
}
