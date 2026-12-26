import 'package:flutter/material.dart';

/// HonkLess Material 3 typography scale.
///
/// Roles map directly to [TextTheme] slots so all screens use the same scale:
/// - heroMetric (`displaySmall`): live dB reading
/// - screenMetric (`headlineSmall`): points totals and primary values
/// - sectionTitle (`titleLarge`): screen and section headings
/// - cardTitle (`titleMedium`): card/banner titles and status text
/// - body (`bodyLarge` / `bodyMedium`): explanatory copy
/// - button (`labelLarge`), chip (`labelMedium`): controls and badges
abstract final class AppTypography {
  static const double _fontSizeHero = 36;
  static const double _fontSizeHeadline = 24;
  static const double _fontSizeTitleLarge = 20;
  static const double _fontSizeTitleMedium = 16;
  static const double _fontSizeBodyLarge = 16;
  static const double _fontSizeBodyMedium = 14;
  static const double _fontSizeLabelLarge = 14;
  static const double _fontSizeLabelMedium = 13;

  static const FontWeight _bold = FontWeight.w700;
  static const FontWeight _semibold = FontWeight.w600;
  static const FontWeight _regular = FontWeight.w400;

  /// Uses the platform system font; no bundled font asset is required.
  static TextTheme get scale => const TextTheme(
        displaySmall: TextStyle(
          fontSize: _fontSizeHero,
          fontWeight: _bold,
          height: 1.2,
          letterSpacing: -0.5,
        ),
        headlineSmall: TextStyle(
          fontSize: _fontSizeHeadline,
          fontWeight: _bold,
          height: 1.25,
        ),
        titleLarge: TextStyle(
          fontSize: _fontSizeTitleLarge,
          fontWeight: _semibold,
          height: 1.3,
        ),
        titleMedium: TextStyle(
          fontSize: _fontSizeTitleMedium,
          fontWeight: _semibold,
          height: 1.35,
        ),
        bodyLarge: TextStyle(
          fontSize: _fontSizeBodyLarge,
          fontWeight: _regular,
          height: 1.5,
        ),
        bodyMedium: TextStyle(
          fontSize: _fontSizeBodyMedium,
          fontWeight: _regular,
          height: 1.45,
        ),
        labelLarge: TextStyle(
          fontSize: _fontSizeLabelLarge,
          fontWeight: _semibold,
          height: 1.3,
        ),
        labelMedium: TextStyle(
          fontSize: _fontSizeLabelMedium,
          fontWeight: _bold,
          height: 1.3,
        ),
      );
}
