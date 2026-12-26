import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/constants/app_strings.dart';
import 'core/theme/app_theme.dart';
import 'features/monitoring/domain/models/noise_session.dart';
import 'features/monitoring/presentation/controllers/monitoring_controller.dart';
import 'features/onboarding/presentation/screens/onboarding_screen.dart';
import 'features/settings_privacy/domain/models/app_preferences.dart';
import 'features/settings_privacy/presentation/controllers/settings_controller.dart';
import 'shared/widgets/app_shell.dart';

/// Root widget. Observes app lifecycle so backgrounding always releases the
/// microphone, even if the OS suspends the process before widget disposal.
class HonkLessApp extends StatefulWidget {
  const HonkLessApp({super.key});

  @override
  State<HonkLessApp> createState() => _HonkLessAppState();
}

class _HonkLessAppState extends State<HonkLessApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // `inactive` is transient (e.g. a permission dialog), so capture continues
    // until the app is actually backgrounded or detached.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      final controller = context.read<MonitoringController>();
      controller.cancelLocationTagging();
      if (controller.hasActiveTasks) {
        unawaited(controller.stop(reason: SessionEndReason.backgrounded));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Select only display preferences and the onboarding gate so unrelated
    // settings/consent notifications do not rebuild the whole MaterialApp.
    final prefs = context.select<SettingsController, AppPreferences>(
      (settings) => settings.preferences,
    );
    final onboardingCompleted = context.select<SettingsController, bool>(
      (settings) => settings.consent.onboardingCompleted,
    );
    final media = MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(prefs.textSize.scale),
      disableAnimations: prefs.reduceMotion,
    );
    return MediaQuery(
      data: media,
      child: MaterialApp(
        title: AppStrings.appName,
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(highContrast: prefs.highContrast),
        darkTheme: AppTheme.dark(highContrast: prefs.highContrast),
        themeMode: prefs.themeMode.themeMode,
        home: onboardingCompleted
            ? const AppShell()
            : const OnboardingScreen(),
      ),
    );
  }
}
