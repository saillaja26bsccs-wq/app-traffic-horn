import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/app.dart';
import 'package:honkless/core/constants/app_strings.dart';
import 'package:honkless/core/permissions/permission_service.dart';
import 'package:honkless/core/services/app_dependencies.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'package:honkless/features/monitoring/presentation/screens/monitoring_screen.dart';
import 'package:honkless/features/rewards/presentation/controllers/rewards_controller.dart';
import 'package:honkless/features/settings_privacy/presentation/controllers/settings_controller.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

class _RecordingPermissionService extends PermissionService {
  const _RecordingPermissionService({
    this.microphone = PermissionStatus.denied,
    this.location = PermissionStatus.denied,
  });

  final PermissionStatus microphone;
  final PermissionStatus location;

  int microphoneRequests = 0;
  int locationRequests = 0;

  @override
  Future<PermissionSnapshot> snapshot() async => PermissionSnapshot(
        microphone: microphone,
        location: location,
      );

  @override
  Future<PermissionStatus> requestMicrophone() async {
    microphoneRequests++;
    return microphone;
  }

  @override
  Future<PermissionStatus> requestLocation() async {
    locationRequests++;
    return location;
  }
}

Widget _appWith(SettingsController settings) => MultiProvider(
      providers: [
        Provider<AppDependencies>.value(
          value: AppDependencies(database: InMemoryLocalDatabase()),
        ),
        ChangeNotifierProvider(create: (_) => MonitoringController()),
        ChangeNotifierProvider(create: (_) => RewardsController()),
        ChangeNotifierProvider<SettingsController>.value(value: settings),
      ],
      child: const HonkLessApp(),
    );

void main() {
  testWidgets('first launch explains permissions and data without requesting them',
      (tester) async {
    final settings = SettingsController();
    await tester.pumpWidget(_appWith(settings));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.onboardingTitle), findsOneWidget);
    expect(find.text(AppStrings.onboardingMicrophoneTitle), findsOneWidget);
    expect(find.text(AppStrings.onboardingLocationTitle), findsOneWidget);
    expect(find.text(AppStrings.onboardingProcessedTitle), findsOneWidget);
    expect(find.text(AppStrings.onboardingNotCollectedTitle), findsOneWidget);
    expect(find.text(AppStrings.onboardingGetStarted), findsOneWidget);
    expect(find.text(AppStrings.onboardingWithoutLocation), findsOneWidget);

    await tester.tap(find.text(AppStrings.onboardingWithoutLocation));
    await tester.pumpAndSettle();
    expect(settings.consent.onboardingCompleted, isTrue);
    expect(settings.consent.locationDeclined, isTrue);
    expect(settings.consent.aggregationOptIn, isFalse);
    expect(find.text('Welcome to HonkLess'), findsOneWidget);
  });

  testWidgets('Get started completes onboarding without location opt-out',
      (tester) async {
    final settings = SettingsController();
    await tester.pumpWidget(_appWith(settings));
    await tester.pumpAndSettle();

    await tester.tap(find.text(AppStrings.onboardingGetStarted));
    await tester.pumpAndSettle();

    expect(settings.consent.onboardingCompleted, isTrue);
    expect(settings.consent.locationDeclined, isFalse);
    expect(find.text('Welcome to HonkLess'), findsOneWidget);
  });

  testWidgets('MonitoringScreen asks for microphone only on Start and handles denial',
      (tester) async {
    final permissions = _RecordingPermissionService();
    final controller = MonitoringController();
    await tester.pumpWidget(
      MaterialApp(
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider<MonitoringController>.value(value: controller),
            ChangeNotifierProvider(create: (_) => SettingsController()),
          ],
          child: MonitoringScreen(permissionService: permissions),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(permissions.microphoneRequests, 0);
    expect(permissions.locationRequests, 0);

    await tester.tap(find.text('Start monitoring'));
    await tester.pumpAndSettle();

    expect(permissions.microphoneRequests, 1);
    expect(controller.isMonitoring, isFalse);
    expect(find.text(AppStrings.microphoneDenied), findsOneWidget);
    expect(find.bySemanticsLabel(contains('Microphone permission')), findsWidgets);
  });

  testWidgets('blocked microphone offers Open device settings', (tester) async {
    final permissions = const _RecordingPermissionService(
      microphone: PermissionStatus.permanentlyDenied,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => MonitoringController()),
            ChangeNotifierProvider(create: (_) => SettingsController()),
          ],
          child: MonitoringScreen(permissionService: permissions),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Start monitoring'));
    await tester.pumpAndSettle();

    expect(find.text(AppStrings.microphoneBlocked), findsOneWidget);
    expect(find.text('Open device settings'), findsOneWidget);
  });

  testWidgets('optional location is requested only on Enable location and handles denial',
      (tester) async {
    final permissions = _RecordingPermissionService(
      microphone: PermissionStatus.granted,
      location: PermissionStatus.denied,
    );
    await tester.pumpWidget(
      MaterialApp(
        home: MultiProvider(
          providers: [
            ChangeNotifierProvider(create: (_) => MonitoringController()),
            ChangeNotifierProvider(create: (_) => SettingsController()),
          ],
          child: MonitoringScreen(permissionService: permissions),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(permissions.locationRequests, 0);
    await tester.tap(find.text('Enable location'));
    await tester.pumpAndSettle();

    expect(permissions.locationRequests, 1);
    expect(find.text(AppStrings.locationDenied), findsOneWidget);
    expect(find.text('Location not granted'), findsOneWidget);
  });
}
