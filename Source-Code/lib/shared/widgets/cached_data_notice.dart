import 'package:flutter/material.dart';

import '../../core/constants/app_icons.dart';
import '../../core/constants/app_spacing.dart';
import 'warning_banner.dart';

/// Explicitly labels fallback content as cached (never live/current) with the
/// exact UTC time it was last refreshed, the exact reason live data is
/// unavailable, and an optional retry action.
class CachedDataNotice extends StatelessWidget {
  const CachedDataNotice({
    super.key,
    required this.lastUpdatedLabel,
    required this.explanation,
    this.title = 'Cached data · not live',
    this.onRetry,
    this.retryLabel = 'Try again',
  });

  final String title;
  final String lastUpdatedLabel;
  final String explanation;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WarningBanner.warning(
            title: title,
            message: '$lastUpdatedLabel. $explanation',
            icon: AppIcons.history,
          ),
          if (onRetry != null) ...[
            const SizedBox(height: AppSpacing.xs),
            SizedBox(
              height: AppSpacing.minTouchTarget,
              child: OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(AppIcons.refresh),
                label: Text(retryLabel),
              ),
            ),
          ],
        ],
      );
}

/// Clear, honest notice when background map tiles cannot be fetched.
///
/// Does not substitute an unrelated basemap or pretend the background map is
/// current. The list view and local/cached overlays remain usable.
class TileUnavailableNotice extends StatelessWidget {
  const TileUnavailableNotice({
    super.key,
    required this.error,
    this.onRetryTiles,
    this.onUseListView,
  });

  final String error;
  final VoidCallback? onRetryTiles;
  final VoidCallback? onUseListView;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WarningBanner.warning(
            title: 'Background map tiles unavailable',
            message: error,
            icon: AppIcons.map,
          ),
          if (onRetryTiles != null || onUseListView != null) ...[
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                if (onRetryTiles != null)
                  Expanded(
                    child: SizedBox(
                      height: AppSpacing.minTouchTarget,
                      child: OutlinedButton.icon(
                        onPressed: onRetryTiles,
                        icon: const Icon(AppIcons.refresh),
                        label: const Text('Retry map tiles'),
                      ),
                    ),
                  ),
                if (onRetryTiles != null && onUseListView != null)
                  const SizedBox(width: AppSpacing.xs),
                if (onUseListView != null)
                  Expanded(
                    child: SizedBox(
                      height: AppSpacing.minTouchTarget,
                      child: OutlinedButton.icon(
                        onPressed: onUseListView,
                        icon: const Icon(AppIcons.history),
                        label: const Text('Use list view'),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      );
}
