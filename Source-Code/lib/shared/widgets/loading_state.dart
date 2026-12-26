import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';

/// Consistent accessible loading indicator used across screens while
/// permissions or local data are being read.
class LoadingState extends StatelessWidget {
  const LoadingState({
    super.key,
    this.message = 'Loading…',
    this.compact = false,
  });

  final String message;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final indicator = SizedBox(
      width: compact ? 20 : 28,
      height: compact ? 20 : 28,
      child: CircularProgressIndicator(
        strokeWidth: compact ? 2 : 3,
        color: theme.colorScheme.primary,
      ),
    );
    final text = Text(
      message,
      style: theme.textTheme.bodyMedium?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
      ),
      textAlign: TextAlign.center,
    );

    return Semantics(
      label: message,
      container: true,
      child: ExcludeSemantics(
        child: Padding(
          padding: EdgeInsets.all(compact ? AppSpacing.xs : AppSpacing.lg),
          child: compact
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    indicator,
                    const SizedBox(width: AppSpacing.sm),
                    Flexible(child: text),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    indicator,
                    const SizedBox(height: AppSpacing.md),
                    text,
                  ],
                ),
        ),
      ),
    );
  }
}
