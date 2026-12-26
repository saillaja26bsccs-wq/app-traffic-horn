import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'core/services/app_dependencies.dart';
import 'features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'features/rewards/presentation/controllers/rewards_controller.dart';
import 'features/settings_privacy/presentation/controllers/settings_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final dependencies = AppDependencies();
  await dependencies.initialize();

  final rewardsController = RewardsController(
    repository: dependencies.rewardRepository,
    claimService: dependencies.rewardClaimService,
    providerStatus: dependencies.rewardProviderStatus,
  );
  final monitoringController = MonitoringController(
    meter: dependencies.noiseMeterService,
    sessionRepository: dependencies.sessionRepository,
    locationTagger: dependencies.locationTaggingService,
    onSessionSaved: (session) {
      dependencies.localHotspotRepository.invalidate();
      unawaited(rewardsController.recordSession(session));
    },
  );
  final settingsController = SettingsController(
    consent: dependencies.consentRepository,
    preferences: dependencies.preferencesRepository,
    localData: dependencies.localDataService,
  );
  await Future.wait(<Future<void>>[
    rewardsController.load(),
    settingsController.load(),
  ]);

  runApp(
    MultiProvider(
      providers: [
        Provider<AppDependencies>.value(value: dependencies),
        ChangeNotifierProvider<MonitoringController>.value(
          value: monitoringController,
        ),
        ChangeNotifierProvider<RewardsController>.value(
          value: rewardsController,
        ),
        ChangeNotifierProvider<SettingsController>.value(
          value: settingsController,
        ),
      ],
      child: const HonkLessApp(),
    ),
  );
}
