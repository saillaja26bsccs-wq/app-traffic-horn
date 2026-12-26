import 'package:shared_preferences/shared_preferences.dart';

import '../domain/models/app_preferences.dart';

/// Persists local appearance/accessibility preferences only.
///
/// Uses its own `honkless.prefs.` prefix so privacy consent keys remain
/// independent and user display settings survive "Clear local data".
class SharedPrefsPreferencesRepository implements PreferencesRepository {
  static const _prefix = 'honkless.prefs.';

  SharedPrefsPreferencesRepository({SharedPreferences? prefs}) : _prefs = prefs;

  SharedPreferences? _prefs;

  Future<SharedPreferences> _instance() async =>
      _prefs ??= await SharedPreferences.getInstance();

  @override
  Future<AppPreferences> load() async {
    final prefs = await _instance();
    return AppPreferences.fromMap(
      <String, Object?>{
        for (final key in AppPreferenceKeysValues.keys)
          '${_prefix}$key': prefs.get('${_prefix}$key'),
      },
      prefix: _prefix,
    );
  }

  @override
  Future<void> save(AppPreferences preferences) async {
    final prefs = await _instance();
    await Future.wait(<Future<bool>>[
      for (final entry in preferences.toMap(prefix: _prefix).entries)
        entry.value is String
            ? prefs.setString(entry.key, entry.value as String)
            : prefs.setBool(entry.key, entry.value as bool),
    ]);
  }

  Future<void> clear() async {
    final prefs = await _instance();
    await Future.wait(<Future<bool>>[
      for (final key in AppPreferenceKeysValues.keys)
        prefs.remove('${_prefix}$key'),
    ]);
  }
}

abstract final class AppPreferenceKeysValues {
  static const List<String> keys = <String>[
    AppPreferenceKeys.themeMode,
    AppPreferenceKeys.textSize,
    AppPreferenceKeys.reduceMotion,
    AppPreferenceKeys.highContrast,
  ];
}
