import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/app.dart';
import 'package:honkless/core/services/app_dependencies.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/monitoring/domain/models/noise_session.dart';
import 'package:honkless/features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'package:honkless/features/rewards/presentation/controllers/rewards_controller.dart';
import 'package:honkless/features/settings_privacy/domain/models/privacy_models.dart';
import 'package:honkless/features/settings_privacy/presentation/controllers/settings_controller.dart';
import 'package:provider/provider.dart';

import 'features/monitoring/fakes/fake_noise_meter_service.dart';

Widget _app(MonitoringController controller, FakeNoiseMeterService meter) =>
    MultiProvider(
      providers: [
        Provider<AppDependencies>.value(
          value: AppDependencies(database: InMemoryLocalDatabase()),
        ),
        ChangeNotifierProvider<MonitoringController>.value(
          value: controller,
        ),
        ChangeNotifierProvider(create: (_) => RewardsController()),
        ChangeNotifierProvider(
          create: (_) => SettingsController(
            initialConsent: const PrivacyConsent(onboardingCompleted: true),
          ),
        ),
      ],
      child: const HonkLessApp(),
    );

void main() {
  for (final state in <AppLifecycleState>[
    AppLifecycleState.paused,
    AppLifecycleState.hidden,
    AppLifecycleState.detached,
  ]) {
    testWidgets('backgrounding ($state) releases the microphone',
        (tester) async {
      addTearDown(() =>
          WidgetsBinding.instance
              .handleAppLifecycleStateChanged(AppLifecycleState.resumed));
      final meter = FakeNoiseMeterService();
      final controller = MonitoringController(
        meter: meter,
        sessionRepository: RecordingSessionRepository(),
      );
      addTearDown(controller.dispose);

      await tester.pumpWidget(_app(controller, meter));
      await tester.pumpAndSettle();

      await controller.start();
      expect(controller.isMonitoring, isTrue);
      expect(meter.startCalls, 1);
      expect(meter.stopCalls, 0);

      // Transient inactivity (e.g. permission dialog) must not stop capture.
      WidgetsBinding.instance
          .handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(controller.isMonitoring, isTrue);
      expect(meter.stopCalls, 0);

      WidgetsBinding.instance.handleAppLifecycleStateChanged(state);
      await tester.pump();
      await tester.pump();
      expect(controller.status, MonitoringStatus.idle);
      expect(controller.hasActiveTasks, isFalse);
      expect(controller.isMicrophoneActive, isFalse);
      expect(controller.lastEndReason, SessionEndReason.backgrounded);
      expect(meter.stopCalls, 1);
    });
  }
}
