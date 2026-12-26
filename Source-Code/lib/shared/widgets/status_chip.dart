import 'package:flutter/material.dart';

import '../../core/constants/app_icons.dart';
import '../../core/constants/app_spacing.dart';
import '../../core/theme/honkless_colors.dart';

enum StatusKind { verified, pending, rejected, info }

/// Theme-aware semantic status pill with a single accessible label.
class StatusChip extends StatelessWidget {
  final String label;
  final StatusKind kind;

  const StatusChip({super.key, required this.label, required this.kind});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final semantic = context.honklessColors;
    final (bg, fg, icon) = switch (kind) {
      StatusKind.verified => (
          semantic.verified,
          semantic.onVerified,
          AppIcons.verified,
        ),
      StatusKind.pending => (
          semantic.pending,
          semantic.onPending,
          AppIcons.pending,
        ),
      StatusKind.rejected => (
          semantic.rejected,
          semantic.onRejected,
          AppIcons.rejected,
        ),
      StatusKind.info => (
          scheme.secondaryContainer,
          scheme.onSecondaryContainer,
          AppIcons.info,
        ),
    };

    return Semantics(
      label: 'Status: $label',
      container: true,
      child: ExcludeSemantics(
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: AppSpacing.iconSmall, color: fg),
              const SizedBox(width: AppSpacing.xxs),
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
