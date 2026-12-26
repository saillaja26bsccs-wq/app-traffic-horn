import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/theme/honkless_colors.dart';
import '../../features/monitoring/domain/models/noise_reading.dart';

/// Theme-aware pill for the four noise bands, sharing StatusChip styling.
class NoiseBandBadge extends StatelessWidget {
  final NoiseBand band;
  final bool compact;

  const NoiseBandBadge({
    super.key,
    required this.band,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.honklessColors;
    final (bg, fg) = switch (band) {
      NoiseBand.quiet => (semantic.quiet, semantic.onQuiet),
      NoiseBand.moderate => (semantic.moderate, semantic.onModerate),
      NoiseBand.loud => (semantic.loud, semantic.onLoud),
      NoiseBand.veryLoud => (semantic.veryLoud, semantic.onVeryLoud),
    };

    return Semantics(
      label: 'Noise level: ${band.label}',
      container: true,
      child: ExcludeSemantics(
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? AppSpacing.xs : AppSpacing.sm,
            vertical: AppSpacing.xs,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(AppSpacing.chipRadius),
          ),
          child: Text(
            band.label,
            style: theme.textTheme.labelMedium?.copyWith(color: fg),
          ),
        ),
      ),
    );
  }
}
