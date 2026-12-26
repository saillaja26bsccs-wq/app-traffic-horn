import '../../../../core/models/model_validation.dart';

/// Stable keys for persisted user preferences.
abstract final class UserPreferenceKeys {
  static const String onboardingCompleted = 'onboardingCompleted';
  static const String microphoneExplained = 'microphoneExplained';
  static const String locationExplained = 'locationExplained';
  static const String locationDeclined = 'locationDeclined';
  static const String aggregationOptIn = 'aggregationOptIn';
}

/// Typed user preferences and privacy consent.
///
/// All switches default to the most privacy-preserving value (false). Preferences
/// are user settings, not measurement records; [toMap]/[fromMap] serialize them
/// for local storage with strict boolean validation.
class PrivacyConsent {
  const PrivacyConsent({
    this.onboardingCompleted = false,
    this.microphoneExplained = false,
    this.locationExplained = false,
    this.locationDeclined = false,
    this.aggregationOptIn = false,
  });

  factory PrivacyConsent.fromMap(Map<String, Object?> map, {String prefix = ''}) =>
      PrivacyConsent(
        onboardingCompleted: ModelValidation.boolean(
          map['${prefix}${UserPreferenceKeys.onboardingCompleted}'],
          UserPreferenceKeys.onboardingCompleted,
        ),
        microphoneExplained: ModelValidation.boolean(
          map['${prefix}${UserPreferenceKeys.microphoneExplained}'],
          UserPreferenceKeys.microphoneExplained,
        ),
        locationExplained: ModelValidation.boolean(
          map['${prefix}${UserPreferenceKeys.locationExplained}'],
          UserPreferenceKeys.locationExplained,
        ),
        locationDeclined: ModelValidation.boolean(
          map['${prefix}${UserPreferenceKeys.locationDeclined}'],
          UserPreferenceKeys.locationDeclined,
        ),
        aggregationOptIn: ModelValidation.boolean(
          map['${prefix}${UserPreferenceKeys.aggregationOptIn}'],
          UserPreferenceKeys.aggregationOptIn,
        ),
      );

  final bool onboardingCompleted;
  final bool microphoneExplained;
  final bool locationExplained;
  final bool locationDeclined;
  final bool aggregationOptIn;

  Map<String, bool> toMap({String prefix = ''}) => <String, bool>{
        '${prefix}${UserPreferenceKeys.onboardingCompleted}':
            onboardingCompleted,
        '${prefix}${UserPreferenceKeys.microphoneExplained}':
            microphoneExplained,
        '${prefix}${UserPreferenceKeys.locationExplained}': locationExplained,
        '${prefix}${UserPreferenceKeys.locationDeclined}': locationDeclined,
        '${prefix}${UserPreferenceKeys.aggregationOptIn}': aggregationOptIn,
      };

  PrivacyConsent copyWith({
    bool? onboardingCompleted,
    bool? microphoneExplained,
    bool? locationExplained,
    bool? locationDeclined,
    bool? aggregationOptIn,
  }) {
    return PrivacyConsent(
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      microphoneExplained: microphoneExplained ?? this.microphoneExplained,
      locationExplained: locationExplained ?? this.locationExplained,
      locationDeclined: locationDeclined ?? this.locationDeclined,
      aggregationOptIn: aggregationOptIn ?? this.aggregationOptIn,
    );
  }
}

/// Alias making the user-preferences role of [PrivacyConsent] explicit.
typedef UserPreferences = PrivacyConsent;

abstract class ConsentRepository {
  Future<PrivacyConsent> load();
  Future<void> save(PrivacyConsent consent);
}

abstract class LocalDataService {
  Future<void> deleteAllLocalData();
}
