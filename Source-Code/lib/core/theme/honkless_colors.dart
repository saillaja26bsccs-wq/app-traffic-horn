import 'package:flutter/material.dart';

import '../constants/app_colors.dart';

/// Theme extension carrying HonkLess's theme-aware semantic colors.
///
/// Widgets read this through `Theme.of(context).honklessColors` instead of
/// hard-coding light/dark constants, so noise bands, zone statuses and warning
/// banners stay readable under both system themes.
@immutable
class HonkLessColors extends ThemeExtension<HonkLessColors> {
  const HonkLessColors({
    required this.quiet,
    required this.onQuiet,
    required this.moderate,
    required this.onModerate,
    required this.loud,
    required this.onLoud,
    required this.veryLoud,
    required this.onVeryLoud,
    required this.verified,
    required this.onVerified,
    required this.pending,
    required this.onPending,
    required this.rejected,
    required this.onRejected,
    required this.warningContainer,
    required this.onWarningContainer,
  });

  const HonkLessColors.light()
      : quiet = AppColors.lightQuiet,
        onQuiet = AppColors.lightOnQuiet,
        moderate = AppColors.lightModerate,
        onModerate = AppColors.lightOnModerate,
        loud = AppColors.lightLoud,
        onLoud = AppColors.lightOnLoud,
        veryLoud = AppColors.lightVeryLoud,
        onVeryLoud = AppColors.lightOnVeryLoud,
        verified = AppColors.lightQuiet,
        onVerified = AppColors.lightOnQuiet,
        pending = AppColors.lightModerate,
        onPending = AppColors.lightOnModerate,
        rejected = AppColors.lightRejected,
        onRejected = AppColors.lightOnRejected,
        warningContainer = AppColors.lightWarningContainer,
        onWarningContainer = AppColors.lightOnWarningContainer;

  const HonkLessColors.dark()
      : quiet = AppColors.darkQuiet,
        onQuiet = AppColors.darkOnQuiet,
        moderate = AppColors.darkModerate,
        onModerate = AppColors.darkOnModerate,
        loud = AppColors.darkLoud,
        onLoud = AppColors.darkOnLoud,
        veryLoud = AppColors.darkVeryLoud,
        onVeryLoud = AppColors.darkOnVeryLoud,
        verified = AppColors.darkQuiet,
        onVerified = AppColors.darkOnQuiet,
        pending = AppColors.darkModerate,
        onPending = AppColors.darkOnModerate,
        rejected = AppColors.darkRejected,
        onRejected = AppColors.darkOnRejected,
        warningContainer = AppColors.darkWarningContainer,
        onWarningContainer = AppColors.darkOnWarningContainer;

  final Color quiet;
  final Color onQuiet;
  final Color moderate;
  final Color onModerate;
  final Color loud;
  final Color onLoud;
  final Color veryLoud;
  final Color onVeryLoud;
  final Color verified;
  final Color onVerified;
  final Color pending;
  final Color onPending;
  final Color rejected;
  final Color onRejected;
  final Color warningContainer;
  final Color onWarningContainer;

  @override
  HonkLessColors copyWith({
    Color? quiet,
    Color? onQuiet,
    Color? moderate,
    Color? onModerate,
    Color? loud,
    Color? onLoud,
    Color? veryLoud,
    Color? onVeryLoud,
    Color? verified,
    Color? onVerified,
    Color? pending,
    Color? onPending,
    Color? rejected,
    Color? onRejected,
    Color? warningContainer,
    Color? onWarningContainer,
  }) =>
      HonkLessColors(
        quiet: quiet ?? this.quiet,
        onQuiet: onQuiet ?? this.onQuiet,
        moderate: moderate ?? this.moderate,
        onModerate: onModerate ?? this.onModerate,
        loud: loud ?? this.loud,
        onLoud: onLoud ?? this.onLoud,
        veryLoud: veryLoud ?? this.veryLoud,
        onVeryLoud: onVeryLoud ?? this.onVeryLoud,
        verified: verified ?? this.verified,
        onVerified: onVerified ?? this.onVerified,
        pending: pending ?? this.pending,
        onPending: onPending ?? this.onPending,
        rejected: rejected ?? this.rejected,
        onRejected: onRejected ?? this.onRejected,
        warningContainer: warningContainer ?? this.warningContainer,
        onWarningContainer: onWarningContainer ?? this.onWarningContainer,
      );

  @override
  HonkLessColors lerp(HonkLessColors? other, double t) {
    if (other is! HonkLessColors) return this;
    return HonkLessColors(
      quiet: Color.lerp(quiet, other.quiet, t)!,
      onQuiet: Color.lerp(onQuiet, other.onQuiet, t)!,
      moderate: Color.lerp(moderate, other.moderate, t)!,
      onModerate: Color.lerp(onModerate, other.onModerate, t)!,
      loud: Color.lerp(loud, other.loud, t)!,
      onLoud: Color.lerp(onLoud, other.onLoud, t)!,
      veryLoud: Color.lerp(veryLoud, other.veryLoud, t)!,
      onVeryLoud: Color.lerp(onVeryLoud, other.onVeryLoud, t)!,
      verified: Color.lerp(verified, other.verified, t)!,
      onVerified: Color.lerp(onVerified, other.onVerified, t)!,
      pending: Color.lerp(pending, other.pending, t)!,
      onPending: Color.lerp(onPending, other.onPending, t)!,
      rejected: Color.lerp(rejected, other.rejected, t)!,
      onRejected: Color.lerp(onRejected, other.onRejected, t)!,
      warningContainer:
          Color.lerp(warningContainer, other.warningContainer, t)!,
      onWarningContainer:
          Color.lerp(onWarningContainer, other.onWarningContainer, t)!,
    );
  }
}

/// Convenience accessor for the semantic palette of the current theme.
extension HonkLessColorsX on BuildContext {
  HonkLessColors get honklessColors =>
      Theme.of(this).extension<HonkLessColors>() ?? const HonkLessColors.light();
}
