import '../domain/models/app_preferences.dart';

/// Non-persistent [PreferencesRepository] for tests and browser preview stubs.
class InMemoryPreferencesRepository implements PreferencesRepository {
  AppPreferences _preferences = const AppPreferences();

  @override
  Future<AppPreferences> load() async => _preferences;

  @override
  Future<void> save(AppPreferences preferences) async {
    _preferences = preferences;
  }
}
