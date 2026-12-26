import 'package:flutter/material.dart';

/// HonkLess Material 3 color tokens.
///
/// Brand seeds generate the tonal [ColorScheme] via `ColorScheme.fromSeed`.
/// Semantic pairs are explicit so text/icon contrast is guaranteed in both
/// light and dark themes (all >= 4.5:1 WCAG AA; see docs/design_system.md).
class AppColors {
  AppColors._();

  // Brand seed (primary = 5.25:1 with white)
  static const seed = Color(0xFF1F7A5C);
  static const seedSecondary = Color(0xFF3E6B8F);

  // Light-theme semantic pairs: (container color, on-container color)
  static const lightQuiet = Color(0xFF1E6B32);
  static const lightOnQuiet = Color(0xFFFFFFFF);
  static const lightModerate = Color(0xFF8D4E00);
  static const lightOnModerate = Color(0xFFFFFFFF);
  static const lightLoud = Color(0xFFB3380E);
  static const lightOnLoud = Color(0xFFFFFFFF);
  static const lightVeryLoud = Color(0xFFA31616);
  static const lightOnVeryLoud = Color(0xFFFFFFFF);
  static const lightRejected = Color(0xFF5F6368);
  static const lightOnRejected = Color(0xFFFFFFFF);
  static const lightWarningContainer = Color(0xFFFFE0B2);
  static const lightOnWarningContainer = Color(0xFF3A1F00);

  // Dark-theme semantic pairs: (container color, on-container color)
  static const darkQuiet = Color(0xFF1B4D2B);
  static const darkOnQuiet = Color(0xFFB7F4C2);
  static const darkModerate = Color(0xFF5A3600);
  static const darkOnModerate = Color(0xFFFFD59E);
  static const darkLoud = Color(0xFF6B230C);
  static const darkOnLoud = Color(0xFFFFCBB8);
  static const darkVeryLoud = Color(0xFF6E1414);
  static const darkOnVeryLoud = Color(0xFFFFC7C7);
  static const darkRejected = Color(0xFF3C4043);
  static const darkOnRejected = Color(0xFFE8EAED);
  static const darkWarningContainer = Color(0xFF4E2E00);
  static const darkOnWarningContainer = Color(0xFFFFE0B2);
}
