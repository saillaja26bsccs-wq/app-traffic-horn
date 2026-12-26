import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/app.dart';
import 'package:honkless/core/services/app_dependencies.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'package:honkless/features/rewards/presentation/controllers/rewards_controller.dart';
import 'package:honkless/features/settings_privacy/domain/models/privacy_models.dart';
import 'package:honkless/features/settings_privacy/presentation/controllers/settings_controller.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('Home shell renders app explanation, navigation and demo summary',
      (tester) async {
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDependencies>.value(
            value: AppDependencies(database: InMemoryLocalDatabase()),
          ),
          ChangeNotifierProvider(create: (_) => MonitoringController()),
          ChangeNotifierProvider(create: (_) => RewardsController()),
          ChangeNotifierProvider(
            create: (_) => SettingsController(
              initialConsent: const PrivacyConsent(onboardingCompleted: true),
            ),
          ),
        ],
        child: const HonkLessApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Welcome to HonkLess'), findsOneWidget);
    expect(find.text('Measure noise'), findsOneWidget);
    expect(find.text('History'), findsOneWidget);
    expect(find.text('Permission status'), findsOneWidget);
    expect(find.text('Latest session'), findsWidgets);
    expect(find.text('Demo'), findsWidgets);
  });
}
