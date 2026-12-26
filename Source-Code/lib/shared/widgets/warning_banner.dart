import 'package:flutter/material.dart';

import '../../core/constants/app_icons.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/theme/honkless_colors.dart';

enum BannerTone { info, warning, danger, success }

/// Theme-aware informational, caution, danger and success notice.
///
/// Uses Material 3 tonal surfaces and explicit foreground colors so every tone
/// keeps >= 4.5:1 contrast in light and dark themes. A single Semantics label
/// announces the notice without duplicating the icon's label.
class WarningBanner extends StatelessWidget {
  final String message;
  final String? title;
  final BannerTone tone;
  final IconData? icon;

  const WarningBanner({
    super.key,
    required this.message,
    this.title,
    this.tone = BannerTone.warning,
    this.icon,
  });

  const WarningBanner.info({super.key, required this.message, this.title, this.icon})
      : tone = BannerTone.info;
  const WarningBanner.warning({super.key, required this.message, this.title, this.icon})
      : tone = BannerTone.warning;
  const WarningBanner.danger({super.key, required this.message, this.title, this.icon})
      : tone = BannerTone.danger;
  const WarningBanner.success({super.key, required this.message, this.title, this.icon})
      : tone = BannerTone.success;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = context.honklessColors;
    final (bg, fg, defaultIcon) = switch (tone) {
      BannerTone.info => (
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
          AppIcons.info,
        ),
      BannerTone.warning => (
          semantic.warningContainer,
          semantic.onWarningContainer,
          AppIcons.warning,
        ),
      BannerTone.danger => (
          scheme.errorContainer,
          scheme.onErrorContainer,
          AppIcons.danger,
        ),
      BannerTone.success => (
          scheme.primaryContainer,
          scheme.onPrimaryContainer,
          AppIcons.verified,
        ),
    };

    return Semantics(
      label: title == null ? '$tone notice: $message' : '$tone notice: $title. $message',
      container: true,
      child: ExcludeSemantics(
        child: Card(
          color: bg,
          surfaceTintColor: Colors.transparent,
          margin: EdgeInsets.zero,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppSpacing.cardRadius),
            side: BorderSide(color: fg.withOpacity(0.28)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  icon ?? defaultIcon,
                  color: fg,
                  size: AppSpacing.iconStandard,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (title != null) ...[
                        Text(
                          title!,
                          style: theme.textTheme.titleMedium?.copyWith(color: fg),
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                      ],
                      Text(
                        message,
                        style: theme.textTheme.bodyMedium?.copyWith(color: fg),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
