import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/app.dart';
import 'package:honkless/core/constants/app_spacing.dart';
import 'package:honkless/core/services/app_dependencies.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/core/theme/app_theme.dart';
import 'package:honkless/features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'package:honkless/features/rewards/presentation/controllers/rewards_controller.dart';
import 'package:honkless/features/settings_privacy/domain/models/privacy_models.dart';
import 'package:honkless/features/settings_privacy/presentation/controllers/settings_controller.dart';
import 'package:honkless/shared/widgets/app_shell.dart';
import 'package:honkless/shared/widgets/noise_band_badge.dart';
import 'package:honkless/shared/widgets/status_chip.dart';
import 'package:honkless/shared/widgets/warning_banner.dart';
import 'package:provider/provider.dart';

Widget _withProviders(Widget child) => MultiProvider(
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
      child: child,
    );

Finder _homeRow(String title) => find.descendant(
      of: find.byType(ListTile),
      matching: find.text(title),
    );

Finder _navLabel(String label) => find.descendant(
      of: find.byType(NavigationBar).evaluate().isNotEmpty
          ? find.byType(NavigationBar)
          : find.byType(NavigationRail),
      matching: find.text(label),
    );

void main() {
  testWidgets('renders all nav destinations with consistent labels and >=48 dp targets',
      (tester) async {
    await tester.pumpWidget(_withProviders(const HonkLessApp()));
    await tester.pumpAndSettle();

    expect(find.text('Welcome to HonkLess'), findsOneWidget);
    expect(find.byType(WarningBanner), findsWidgets);
    expect(find.byType(StatusChip), findsWidgets);
    expect(find.byType(NoiseBandBadge), findsWidgets);

    // Navigate from Home to Measure noise to verify hero metric and button size.
    await tester.tap(_homeRow('Measure noise'));
    await tester.pumpAndSettle();
    expect(find.text('Live noise monitor'), findsOneWidget);
    expect(find.text('Start monitoring'), findsOneWidget);
    expect(find.bySemanticsLabel(contains('Estimated noise level')), findsOneWidget);
    expect(find.bySemanticsLabel(contains('Noise level: Quiet')), findsOneWidget);
    expect(find.bySemanticsLabel(contains('Estimate only')), findsOneWidget);

    final startButton = tester.getSize(
      find.ancestor(
        of: find.text('Start monitoring'),
        matching: find.byType(ButtonStyleButton),
      ),
    );
    expect(startButton.height, greaterThanOrEqualTo(AppSpacing.minTouchTarget));

    // Return home using the AppBar action.
    await tester.tap(find.byTooltip('Go to home'));
    await tester.pumpAndSettle();
    expect(find.text('Welcome to HonkLess'), findsOneWidget);

    final destinations = [
      ('Noise Map', 'Noise hotspots'),
      ('Zones', 'No-honking zones'),
      ('Rewards', 'Rewards'),
      ('Settings', 'Settings & privacy'),
    ];
    for (final (label, title) in destinations) {
      await tester.tap(_navLabel(label));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(AppBar), matching: find.text(title)),
        findsOneWidget,
      );
      if (label == 'Settings') {
        expect(find.bySemanticsLabel(contains('Privacy first')), findsOneWidget);
      }
      await tester.tap(find.byTooltip('Go to home'));
      await tester.pumpAndSettle();
    }

    expect(
      find.byType(NavigationBar).evaluate().isNotEmpty ||
          find.byType(NavigationRail).evaluate().isNotEmpty,
      isTrue,
    );
  });

  testWidgets('all screens build under the dark theme', (tester) async {
    await tester.pumpWidget(
      _withProviders(
        MaterialApp(
          theme: AppTheme.dark(),
          home: const AppShell(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final label in ['Measure noise', 'Aggregated insights', 'History']) {
      await tester.ensureVisible(_homeRow(label));
      await tester.pumpAndSettle();
      await tester.tap(_homeRow(label));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Go to home'));
      await tester.pumpAndSettle();
    }
    for (final label in ['Noise Map', 'Zones', 'Rewards', 'Settings']) {
      await tester.tap(_navLabel(label));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Go to home'));
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);
    expect(find.byType(WarningBanner), findsWidgets);
  });

  testWidgets('adapts between portrait bottom bar and landscape rail',
      (tester) async {
    // Portrait phone: 360 x 800 dp.
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(_withProviders(const HonkLessApp()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);

    await tester.ensureVisible(_homeRow('History'));
    await tester.pumpAndSettle();
    await tester.tap(_homeRow('History'));
    await tester.pumpAndSettle();
    expect(find.text('Session history'), findsWidgets);
    await tester.tap(find.byTooltip('Back to home'));
    await tester.pumpAndSettle();

    // Landscape phone/tablet: 800 x 360 dp.
    tester.view.physicalSize = const Size(800, 360);
    await tester.pumpAndSettle();

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);

    await tester.tap(find.byTooltip('Settings and privacy'));
    await tester.pumpAndSettle();
    expect(find.text('Settings & privacy'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
