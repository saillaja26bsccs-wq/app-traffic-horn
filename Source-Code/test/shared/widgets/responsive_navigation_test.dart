import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/app.dart';
import 'package:honkless/core/services/app_dependencies.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'package:honkless/features/rewards/presentation/controllers/rewards_controller.dart';
import 'package:honkless/features/settings_privacy/domain/models/privacy_models.dart';
import 'package:honkless/features/settings_privacy/presentation/controllers/settings_controller.dart';
import 'package:honkless/shared/widgets/responsive_navigation.dart';
import 'package:provider/provider.dart';

Widget _app() => MultiProvider(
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
    );

Finder _homeRow(String title) => find.descendant(
      of: find.byType(ListTile),
      matching: find.text(title),
    );

void main() {
  for (final (name, size, expectRail) in <(String, Size, bool)>[
    ('compact portrait phone', const Size(360, 740), false),
    ('tall portrait phone', const Size(411, 915), false),
    ('landscape phone', const Size(800, 360), true),
    ('landscape tablet', const Size(1280, 800), true),
  ]) {
    testWidgets('$name renders without overflow and navigates',
        (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_app());
      await tester.pumpAndSettle();

      expect(
        ResponsiveNavigation.useRail(size),
        expectRail,
        reason: 'navigation mode for $name',
      );
      expect(find.byType(NavigationRail), expectRail ? findsOneWidget : findsNothing);
      expect(find.byType(NavigationBar), expectRail ? findsNothing : findsOneWidget);
      expect(find.text('Welcome to HonkLess'), findsOneWidget);
      expect(tester.takeException(), isNull);

      for (final label in [
        'Measure noise',
        'Noise map',
        'Aggregated insights',
        'Rewards',
        'History',
        'Settings & privacy',
      ]) {
        await tester.ensureVisible(_homeRow(label));
        await tester.pumpAndSettle();
        await tester.tap(_homeRow(label));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        await tester.tap(find.byTooltip('Go to home'));
        await tester.pumpAndSettle();
      }
    });
  }
}
