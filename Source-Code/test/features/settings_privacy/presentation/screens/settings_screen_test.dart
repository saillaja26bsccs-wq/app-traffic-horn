import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/app.dart';
import 'package:honkless/core/permissions/permission_service.dart';
import 'package:honkless/core/services/app_dependencies.dart';
import 'package:honkless/core/services/in_memory_local_storage.dart';
import 'package:honkless/core/theme/app_theme.dart';
import 'package:honkless/features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'package:honkless/features/rewards/presentation/controllers/rewards_controller.dart';
import 'package:honkless/features/settings_privacy/data/in_memory_consent_repository.dart';
import 'package:honkless/features/settings_privacy/data/in_memory_preferences_repository.dart';
import 'package:honkless/features/settings_privacy/data/local_data_service_impl.dart';
import 'package:honkless/features/settings_privacy/domain/models/app_preferences.dart';
import 'package:honkless/features/settings_privacy/domain/models/privacy_models.dart';
import 'package:honkless/features/settings_privacy/presentation/controllers/settings_controller.dart';
import 'package:honkless/features/settings_privacy/presentation/screens/settings_screen.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

class _StubPermissionService extends PermissionService {
  _StubPermissionService({
    this.microphone = PermissionStatus.granted,
    this.location = PermissionStatus.denied,
    this.error,
  });

  PermissionStatus microphone;
  PermissionStatus location;
  Object? error;
  int snapshotCalls = 0;
  int requestCalls = 0;
  int openSettingsCalls = 0;

  @override
  Future<PermissionStatus> requestMicrophone() async {
    requestCalls++;
    throw StateError('Settings screen must not request microphone permission');
  }

  @override
  Future<PermissionStatus> requestLocation() async {
    requestCalls++;
    throw StateError('Settings screen must not request location permission');
  }

  @override
  Future<PermissionSnapshot> snapshot() async {
    snapshotCalls++;
    if (error != null) throw error!;
    return PermissionSnapshot(microphone: microphone, location: location);
  }

  @override
  Future<bool> openSettings() async {
    openSettingsCalls++;
    return true;
  }
}

class _StubLocalDataService implements LocalDataService {
  _StubLocalDataService(this.database, this.consent);

  final InMemoryLocalDatabase database;
  final InMemoryConsentRepository consent;
  int calls = 0;

  @override
  Future<void> deleteAllLocalData() async {
    calls++;
    await database.put('noise_sessions', 's1', <String, Object?>{'id': 's1'});
    await database.put('zone_bookmarks', 'bookmark:z1', <String, Object?>{
      'zoneId': 'z1',
    });
    await LocalDataServiceImpl(
      database: database,
      consent: consent,
    ).deleteAllLocalData();
  }
}

Widget _pump({
  required SettingsController controller,
  PermissionService? permissions,
  VoidCallback? onDataChanged,
}) =>
    MultiProvider(
      providers: [
        Provider<AppDependencies>.value(
          value: AppDependencies(database: InMemoryLocalDatabase()),
        ),
        ChangeNotifierProvider<SettingsController>.value(value: controller),
        ChangeNotifierProvider(create: (_) => MonitoringController()),
        ChangeNotifierProvider(create: (_) => RewardsController()),
      ],
      child: MaterialApp(
        theme: AppTheme.light(),
        home: SettingsScreen(
          permissionService: permissions,
          onDataChanged: onDataChanged,
        ),
      ),
    );

Finder _segment(String label) => find.descendant(
      of: find.byType(SegmentedButton),
      matching: find.text(label),
    );

void main() {
  testWidgets('theme and accessibility settings update controller and app',
      (tester) async {
    final consent = InMemoryConsentRepository();
    final prefsRepo = InMemoryPreferencesRepository();
    final controller = SettingsController(
      consent: consent,
      preferences: prefsRepo,
    );
    final permissions = _StubPermissionService();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<AppDependencies>.value(
            value: AppDependencies(database: InMemoryLocalDatabase()),
          ),
          ChangeNotifierProvider<SettingsController>.value(value: controller),
          ChangeNotifierProvider(create: (_) => MonitoringController()),
          ChangeNotifierProvider(create: (_) => RewardsController()),
        ],
        child: const HonkLessApp(),
      ),
    );
    await tester.pumpAndSettle();

    // Navigate from onboarding to settings via explicit consent flag.
    await controller.completeOnboarding();
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings and privacy'));
    await tester.pumpAndSettle();

    expect(find.text('Theme & accessibility'), findsOneWidget);
    expect(find.text('System'), findsWidgets);

    await tester.tap(_segment('Dark'));
    await tester.pumpAndSettle();
    expect(controller.preferences.themeMode, ThemeModePreference.dark);
    expect(
      tester.widget<MaterialApp>(find.byType(MaterialApp)).themeMode,
      ThemeMode.dark,
    );
    expect((await prefsRepo.load()).themeMode, ThemeModePreference.dark);

    await tester.tap(_segment('XL'));
    await tester.pumpAndSettle();
    expect(controller.preferences.textSize, TextSizePreference.extraLarge);
    final media = tester.widget<MediaQuery>(find.byType(MediaQuery).first);
    expect(media.data.textScaler.scale(16), greaterThan(16));

    await tester.tap(find.text('Reduce motion'));
    await tester.pumpAndSettle();
    expect(controller.preferences.reduceMotion, isTrue);
    expect(
      tester.widget<MediaQuery>(find.byType(MediaQuery).first).data.disableAnimations,
      isTrue,
    );

    await tester.tap(find.text('High contrast'));
    await tester.pumpAndSettle();
    expect(controller.preferences.highContrast, isTrue);
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(
      app.darkTheme!.cardTheme!.shape,
      isNot(equals(AppTheme.dark().cardTheme!.shape)),
    );
    expect(permissions.requestCalls, 0);
  });

  testWidgets('notifications are explicitly off and never request permission',
      (tester) async {
    final controller = SettingsController(
      initialConsent: const PrivacyConsent(onboardingCompleted: true),
    );
    await tester.pumpWidget(
      _pump(controller: controller, permissions: _StubPermissionService()),
    );
    await tester.pumpAndSettle();

    expect(find.text('Notifications'), findsWidgets);
    expect(find.text('Noise alerts & reminders'), findsOneWidget);
    expect(find.text('Not used'), findsOneWidget);
    expect(find.textContaining('no notification service'), findsOneWidget);
    final tile = tester.widget<SwitchListTile>(
      find.ancestor(
        of: find.text('Noise alerts & reminders'),
        matching: find.byType(SwitchListTile),
      ),
    );
    expect(tile.value, isFalse);
    expect(tile.onChanged, isNull);
  });

  testWidgets('permission status is read-only and supports blocked guidance',
      (tester) async {
    final controller = SettingsController(
      initialConsent: const PrivacyConsent(onboardingCompleted: true),
    );
    final permissions = _StubPermissionService(
      microphone: PermissionStatus.permanentlyDenied,
      location: PermissionStatus.denied,
    );
    await tester.pumpWidget(
      _pump(controller: controller, permissions: permissions),
    );
    await tester.pumpAndSettle();

    expect(find.text('Permission status'), findsWidgets);
    expect(find.text('Blocked in settings'), findsOneWidget);
    expect(find.text('Not granted'), findsOneWidget);
    expect(find.text('Device settings'), findsOneWidget);
    expect(permissions.snapshotCalls, 1);
    expect(permissions.requestCalls, 0);

    await tester.tap(find.text('Check status'));
    await tester.pumpAndSettle();
    expect(permissions.snapshotCalls, 2);
    expect(permissions.requestCalls, 0);

    await tester.tap(find.text('Device settings'));
    await tester.pumpAndSettle();
    expect(permissions.openSettingsCalls, 1);
  });

  testWidgets('shows exact permission-status error without fabricating grants',
      (tester) async {
    final controller = SettingsController(
      initialConsent: const PrivacyConsent(onboardingCompleted: true),
    );
    final permissions = _StubPermissionService(error: StateError('plugin missing'));
    await tester.pumpWidget(
      _pump(controller: controller, permissions: permissions),
    );
    await tester.pumpAndSettle();

    expect(find.text('Permission status unavailable'), findsOneWidget);
    expect(find.textContaining('plugin missing'), findsWidgets);
    expect(find.text('Unavailable in browser preview'), findsWidgets);
  });

  testWidgets('data management explains on-device vs backend and clears data',
      (tester) async {
    final database = InMemoryLocalDatabase();
    final consent = InMemoryConsentRepository();
    final prefsRepo = InMemoryPreferencesRepository();
    await consent.save(
      const PrivacyConsent(
        onboardingCompleted: true,
        aggregationOptIn: true,
      ),
    );
    await prefsRepo.save(
      const AppPreferences(
        themeMode: ThemeModePreference.light,
        textSize: TextSizePreference.large,
      ),
    );
    final controller = SettingsController(
      consent: consent,
      preferences: prefsRepo,
      localData: _StubLocalDataService(database, consent),
    );
    await controller.load();
    var changes = 0;

    await tester.pumpWidget(
      _pump(
        controller: controller,
        permissions: _StubPermissionService(),
        onDataChanged: () => changes++,
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Data management'), findsWidgets);
    expect(
      tester
          .widget<SwitchListTile>(
            find.ancestor(
              of: find.text('Share anonymized metrics for hotspots'),
              matching: find.byType(SwitchListTile),
            ),
          )
          .value,
      isTrue,
    );

    await tester.tap(find.text('What remains on this device'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Raw microphone audio is never saved'), findsOneWidget);
    expect(find.textContaining('No account, advertising ID'), findsOneWidget);

    await tester.tap(find.text('What may be shared with a backend'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Today: nothing.'), findsOneWidget);
    expect(find.textContaining('no network transmission occurs'), findsOneWidget);

    await tester.tap(find.text('Clear local data'));
    await tester.pumpAndSettle();
    expect(find.text('Clear local data?'), findsOneWidget);
    expect(
      find.textContaining(
        'What remains: the installed app, bundled demonstration zone examples',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('There is no account or server copy'), findsOneWidget);

    await tester.tap(find.text('Clear data'));
    await tester.pumpAndSettle();

    expect(database.getAll('noise_sessions'), isEmpty);
    expect(database.getAll('zone_bookmarks'), isEmpty);
    expect(controller.consent.aggregationOptIn, isFalse);
    expect(controller.consent.onboardingCompleted, isTrue);
    expect(controller.preferences.themeMode, ThemeModePreference.light);
    expect(controller.preferences.textSize, TextSizePreference.large);
    expect(changes, 1);
    expect(find.textContaining('Local data cleared.'), findsOneWidget);
  });

  testWidgets('clear-data cancel preserves all local records', (tester) async {
    final database = InMemoryLocalDatabase();
    final consent = InMemoryConsentRepository();
    await consent.save(const PrivacyConsent(onboardingCompleted: true));
    await database.put('noise_sessions', 's1', <String, Object?>{'id': 's1'});
    await database.put(
      'zone_bookmarks',
      'bookmark:z1',
      <String, Object?>{'zoneId': 'z1'},
    );
    final controller = SettingsController(
      consent: consent,
      localData: _StubLocalDataService(database, consent),
    );
    await controller.load();

    await tester.pumpWidget(
      _pump(controller: controller, permissions: _StubPermissionService()),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear local data'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(await database.getAll('noise_sessions'), isNotEmpty);
    expect(await database.getAll('zone_bookmarks'), isNotEmpty);
  });
}
