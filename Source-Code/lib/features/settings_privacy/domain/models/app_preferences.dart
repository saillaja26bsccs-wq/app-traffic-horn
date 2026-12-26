import 'package:flutter/material.dart';

import '../../../../core/models/model_validation.dart';

/// Stable keys for locally persisted appearance/accessibility preferences.
abstract final class AppPreferenceKeys {
  static const String themeMode = 'themeMode';
  static const String textSize = 'textSize';
  static const String reduceMotion = 'reduceMotion';
  static const String highContrast = 'highContrast';
}

/// App theme selection. Defaults to the platform setting.
enum ThemeModePreference {
  system,
  light,
  dark;

  String get label => switch (this) {
        ThemeModePreference.system => 'System',
        ThemeModePreference.light => 'Light',
        ThemeModePreference.dark => 'Dark',
      };

  ThemeMode get themeMode => switch (this) {
        ThemeModePreference.system => ThemeMode.system,
        ThemeModePreference.light => ThemeMode.light,
        ThemeModePreference.dark => ThemeMode.dark,
      };
}

/// Accessibility text-size multiplier applied on top of the system font scale.
enum TextSizePreference {
  standard,
  large,
  extraLarge;

  String get label => switch (this) {
        TextSizePreference.standard => 'Standard',
        TextSizePreference.large => 'Large',
        TextSizePreference.extraLarge => 'Extra large',
      };

  double get scale => switch (this) {
        TextSizePreference.standard => 1.0,
        TextSizePreference.large => 1.15,
        TextSizePreference.extraLarge => 1.3,
      };
}

/// Local-only appearance and accessibility preferences.
///
/// These are display settings, not measurement records or account data, and
/// are never included in aggregates or backend payloads.
class AppPreferences {
  const AppPreferences({
    this.themeMode = ThemeModePreference.system,
    this.textSize = TextSizePreference.standard,
    this.reduceMotion = false,
    this.highContrast = false,
  });

  factory AppPreferences.fromMap(Map<String, Object?> map, {String prefix = ''}) =>
      AppPreferences(
        themeMode: ModelValidation.enumValue(
          map['${prefix}${AppPreferenceKeys.themeMode}'],
          AppPreferenceKeys.themeMode,
          ThemeModePreference.values,
          fallback: ThemeModePreference.system,
        ),
        textSize: ModelValidation.enumValue(
          map['${prefix}${AppPreferenceKeys.textSize}'],
          AppPreferenceKeys.textSize,
          TextSizePreference.values,
          fallback: TextSizePreference.standard,
        ),
        reduceMotion: ModelValidation.boolean(
          map['${prefix}${AppPreferenceKeys.reduceMotion}'],
          AppPreferenceKeys.reduceMotion,
        ),
        highContrast: ModelValidation.boolean(
          map['${prefix}${AppPreferenceKeys.highContrast}'],
          AppPreferenceKeys.highContrast,
        ),
      );

  final ThemeModePreference themeMode;
  final TextSizePreference textSize;
  final bool reduceMotion;
  final bool highContrast;

  Map<String, Object?> toMap({String prefix = ''}) => <String, Object?>{
        '${prefix}${AppPreferenceKeys.themeMode}': themeMode.name,
        '${prefix}${AppPreferenceKeys.textSize}': textSize.name,
        '${prefix}${AppPreferenceKeys.reduceMotion}': reduceMotion,
        '${prefix}${AppPreferenceKeys.highContrast}': highContrast,
      };

  AppPreferences copyWith({
    ThemeModePreference? themeMode,
    TextSizePreference? textSize,
    bool? reduceMotion,
    bool? highContrast,
  }) =>
      AppPreferences(
        themeMode: themeMode ?? this.themeMode,
        textSize: textSize ?? this.textSize,
        reduceMotion: reduceMotion ?? this.reduceMotion,
        highContrast: highContrast ?? this.highContrast,
      );
}

/// Local-only storage boundary for [AppPreferences].
abstract class PreferencesRepository {
  Future<AppPreferences> load();
  Future<void> save(AppPreferences preferences);
}
