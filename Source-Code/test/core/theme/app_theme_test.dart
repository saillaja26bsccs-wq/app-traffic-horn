import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/app_colors.dart';
import 'package:honkless/core/constants/app_spacing.dart';
import 'package:honkless/core/theme/app_theme.dart';
import 'package:honkless/core/theme/app_typography.dart';
import 'package:honkless/core/theme/honkless_colors.dart';

double _luminance(Color color) {
  double channel(int value) {
    final normalized = value / 255.0;
    return normalized <= 0.03928
        ? normalized / 12.92
        : math.pow((normalized + 0.055) / 1.055, 2.4).toDouble();
  }

  final r = channel(color.red);
  final g = channel(color.green);
  final b = channel(color.blue);
  return 0.2126 * math.pow(r, 2.4) +
      0.7152 * math.pow(g, 2.4) +
      0.0722 * math.pow(b, 2.4);
}

double _contrast(Color a, Color b) {
  final l1 = _luminance(a);
  final l2 = _luminance(b);
  return (l1 > l2 ? l1 + 0.05 : l2 + 0.05) /
      (l1 > l2 ? l2 + 0.05 : l1 + 0.05);
}

void main() {
  for (final entry in {'light': AppTheme.light(), 'dark': AppTheme.dark()}.entries) {
    group('${entry.key} theme design system', () {
      final theme = entry.value;
      final semantic = theme.extension<HonkLessColors>()!;

      test('uses Material 3 and the shared typography scale', () {
        expect(theme.useMaterial3, isTrue);
        expect(theme.textTheme.displaySmall?.fontSize, 36);
        expect(theme.textTheme.titleLarge?.fontSize, 20);
        expect(theme.textTheme.labelMedium?.fontSize, 13);
        expect(theme.textTheme.bodyMedium?.fontSize,
            AppTypography.scale.bodyMedium?.fontSize);
      });

      test('enforces >= 48 dp touch targets', () {
        expect(theme.filledButtonTheme.style?.minimumSize?.resolve({}),
            Size(AppSpacing.minButtonWidth, AppSpacing.minTouchTarget));
        expect(theme.outlinedButtonTheme.style?.minimumSize?.resolve({}),
            Size(AppSpacing.minButtonWidth, AppSpacing.minTouchTarget));
        expect(theme.textButtonTheme.style?.minimumSize?.resolve({}),
            Size(AppSpacing.minButtonWidth, AppSpacing.minTouchTarget));
        expect(theme.iconButtonTheme.style?.minimumSize?.resolve({}),
            const Size(AppSpacing.minTouchTarget, AppSpacing.minTouchTarget));
        expect(theme.listTileTheme?.minTileHeight, AppSpacing.minTouchTarget);
      });

      test('semantic color pairs meet WCAG AA (4.5:1)', () {
        final pairs = <String, (Color, Color)>{
          'quiet': (semantic.quiet, semantic.onQuiet),
          'moderate': (semantic.moderate, semantic.onModerate),
          'loud': (semantic.loud, semantic.onLoud),
          'veryLoud': (semantic.veryLoud, semantic.onVeryLoud),
          'verified': (semantic.verified, semantic.onVerified),
          'pending': (semantic.pending, semantic.onPending),
          'rejected': (semantic.rejected, semantic.onRejected),
          'warning': (semantic.warningContainer, semantic.onWarningContainer),
        };
        for (final MapEntry(key: name, value: (bg, fg)) in pairs.entries) {
          expect(
            _contrast(bg, fg),
            greaterThanOrEqualTo(4.5),
            reason: '$name contrast in ${entry.key} theme',
          );
        }
      });

      test('brand seed primary has accessible contrast with white', () {
        expect(_contrast(AppColors.seed, Colors.white), greaterThanOrEqualTo(4.5));
      });
    });
  }

  test('light and dark themes provide distinct semantic palettes', () {
    final light = AppTheme.light().extension<HonkLessColors>()!;
    final dark = AppTheme.dark().extension<HonkLessColors>()!;
    expect(light.quiet, isNot(dark.quiet));
    expect(light.warningContainer, isNot(dark.warningContainer));
    expect(light.copyWith(quiet: dark.quiet).quiet, dark.quiet);
    expect(light.lerp(dark, 0.5).quiet, isA<Color>());
  });
}
