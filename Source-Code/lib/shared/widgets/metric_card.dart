import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';

/// Compact Material 3 card for a single numeric metric.
class MetricCard extends StatelessWidget {
  final String label;
  final String value;
  final IconData? icon;
  final String? semanticValue;

  const MetricCard({
    super.key,
    required this.label,
    required this.value,
    this.icon,
    this.semanticValue,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: '$label: ${semanticValue ?? value}',
      container: true,
      child: ExcludeSemantics(
        child: Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    if (icon != null) ...[
                      Icon(
                        icon,
                        size: AppSpacing.iconSmall,
                        color: theme.colorScheme.primary,
                      ),
                      const SizedBox(width: AppSpacing.xs),
                    ],
                    Expanded(
                      child: Text(
                        label,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                Text(value, style: theme.textTheme.headlineSmall),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
