import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/features/settings_privacy/data/in_memory_preferences_repository.dart';
import 'package:honkless/features/settings_privacy/domain/models/app_preferences.dart';

void main() {
  test('defaults are privacy- and accessibility-preserving', () {
    const prefs = AppPreferences();
    expect(prefs.themeMode, ThemeModePreference.system);
    expect(prefs.textSize, TextSizePreference.standard);
    expect(prefs.reduceMotion, isFalse);
    expect(prefs.highContrast, isFalse);
    expect(prefs.themeMode.themeMode, ThemeMode.system);
    expect(prefs.textSize.scale, 1.0);
  });

  test('round-trips all preferences through prefixed maps', () {
    const prefs = AppPreferences(
      themeMode: ThemeModePreference.dark,
      textSize: TextSizePreference.extraLarge,
      reduceMotion: true,
      highContrast: true,
    );
    final decoded = AppPreferences.fromMap(
      prefs.toMap(prefix: 'honkless.prefs.'),
      prefix: 'honkless.prefs.',
    );
    expect(decoded, equals(prefs));
    expect(decoded.textSize.scale, 1.3);
    expect(decoded.themeMode.label, 'Dark');
  });

  test('invalid enum values throw instead of silently defaulting', () {
    expect(
      () => AppPreferences.fromMap(<String, Object?>{'themeMode': 'neon'}),
      throwsFormatException,
    );
    expect(
      () => AppPreferences.fromMap(<String, Object?>{'reduceMotion': 'yes'}),
      throwsFormatException,
    );
  });

  test('in-memory repository persists preference updates', () async {
    final repo = InMemoryPreferencesRepository();
    expect(await repo.load(), const AppPreferences());
    await repo.save(
      const AppPreferences(
        themeMode: ThemeModePreference.light,
        textSize: TextSizePreference.large,
        reduceMotion: true,
      ),
    );
    final loaded = await repo.load();
    expect(loaded.themeMode, ThemeModePreference.light);
    expect(loaded.textSize, TextSizePreference.large);
    expect(loaded.reduceMotion, isTrue);
    expect(loaded.highContrast, isFalse);
  });
}
