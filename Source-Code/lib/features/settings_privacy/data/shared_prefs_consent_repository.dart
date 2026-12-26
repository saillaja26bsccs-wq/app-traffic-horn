import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/privacy_models.dart';

/// Persists onboarding completion, privacy consent and hotspot aggregation opt-in.
class SharedPrefsConsentRepository implements ConsentRepository {
  static const _prefix = 'honkless.consent.';

  SharedPrefsConsentRepository({SharedPreferences? prefs}) : _prefs = prefs;

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async =>
      _prefs ??= await SharedPreferences.getInstance();

  @override
  Future<PrivacyConsent> load() async {
    final prefs = await _instance();
    return PrivacyConsent.fromMap(
      <String, Object?>{
        for (final key in UserPreferenceValues.keys)
          key: prefs.getBool('${_prefix}$key'),
      },
    );
  }

  @override
  Future<void> save(PrivacyConsent consent) async {
    final prefs = await _instance();
    await Future.wait(<Future<bool>>[
      for (final entry in consent.toMap(prefix: _prefix).entries)
        prefs.setBool(entry.key, entry.value),
    ]);
  }

  Future<void> clear() async {
    final prefs = await _instance();
    await Future.wait(<Future<bool>>[
      for (final key in UserPreferenceValues.keys)
        prefs.remove('${_prefix}$key'),
    ]);
  }
}

/// All preference keys handled by [SharedPrefsConsentRepository].
abstract final class UserPreferenceValues {
  static const List<String> keys = <String>[
    UserPreferenceKeys.onboardingCompleted,
    UserPreferenceKeys.microphoneExplained,
    UserPreferenceKeys.locationExplained,
    UserPreferenceKeys.locationDeclined,
    UserPreferenceKeys.aggregationOptIn,
  ];
}
