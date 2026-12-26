import 'package:flutter/foundation.dart';

import '../../data/in_memory_consent_repository.dart';
import '../../data/in_memory_preferences_repository.dart';
import '../../domain/models/app_preferences.dart';
import '../../domain/models/privacy_models.dart';

class SettingsController extends ChangeNotifier {
  SettingsController({
    ConsentRepository? consent,
    PreferencesRepository? preferences,
    LocalDataService? localData,
    PrivacyConsent? initialConsent,
    AppPreferences? initialPreferences,
  })  : _consent = consent ?? InMemoryConsentRepository(),
        _preferences = preferences ?? InMemoryPreferencesRepository(),
        _localData = localData,
        consent = initialConsent ?? const PrivacyConsent(),
        preferences = initialPreferences ?? const AppPreferences();

  final ConsentRepository _consent;
  final PreferencesRepository _preferences;
  final LocalDataService? _localData;

  PrivacyConsent consent;
  AppPreferences preferences;

  Future<void> load() async {
    final results = await Future.wait(<Future<Object>>[
      _consent.load(),
      _preferences.load(),
    ]);
    consent = results[0] as PrivacyConsent;
    preferences = results[1] as AppPreferences;
    notifyListeners();
  }

  /// Completes first-use onboarding WITHOUT requesting any OS permission.
  /// Permissions are requested only when the user opens the related feature.
  Future<void> completeOnboarding({bool withoutLocation = false}) async {
    consent = consent.copyWith(
      onboardingCompleted: true,
      microphoneExplained: true,
      locationExplained: true,
      locationDeclined: withoutLocation,
      aggregationOptIn: false,
    );
    await _consent.save(consent);
    notifyListeners();
  }

  Future<void> setLocationDeclined(bool value) async {
    consent = consent.copyWith(locationDeclined: value);
    await _consent.save(consent);
    notifyListeners();
  }

  Future<void> setAggregationOptIn(bool value) async {
    consent = consent.copyWith(aggregationOptIn: value);
    await _consent.save(consent);
    notifyListeners();
  }

  Future<void> setThemeMode(ThemeModePreference value) async {
    preferences = preferences.copyWith(themeMode: value);
    await _preferences.save(preferences);
    notifyListeners();
  }

  Future<void> setTextSize(TextSizePreference value) async {
    preferences = preferences.copyWith(textSize: value);
    await _preferences.save(preferences);
    notifyListeners();
  }

  Future<void> setReduceMotion(bool value) async {
    preferences = preferences.copyWith(reduceMotion: value);
    await _preferences.save(preferences);
    notifyListeners();
  }

  Future<void> setHighContrast(bool value) async {
    preferences = preferences.copyWith(highContrast: value);
    await _preferences.save(preferences);
    notifyListeners();
  }

  /// Deletes user-generated records and resets privacy consent while keeping
  /// onboarding completion and theme/accessibility preferences on this device.
  Future<void> deleteLocalData() async {
    await _localData?.deleteAllLocalData();
    consent = (await _consent.load()).copyWith(onboardingCompleted: true);
    notifyListeners();
  }
}
