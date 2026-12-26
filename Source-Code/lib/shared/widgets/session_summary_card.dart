import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/constants/app_strings.dart';
import '../demo/demo_session_content.dart';
import '../../features/monitoring/domain/models/noise_session.dart';
import '../../features/monitoring/domain/models/noise_reading.dart';
import 'metric_card.dart';
import 'noise_band_badge.dart';
import 'status_chip.dart';

/// Reusable summary of a single [NoiseSession].
///
/// When [isDemo] is true, a prominent "Demo" chip and illustrative caption
/// make it explicit that the values are sample content, not user measurements.
class SessionSummaryCard extends StatelessWidget {
  const SessionSummaryCard({
    super.key,
    required this.session,
    this.isDemo = false,
    this.title = 'Latest session',
  });

  final NoiseSession session;
  final bool isDemo;
  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final showDemo = isDemo || session.origin.isIllustrative;
    final band = NoiseBandX.fromDb(session.averageDb);
    final durationMinutes = session.duration.inMinutes;
    final activeMinutes = session.activeDuration.inMinutes;
    final parts = <String>[
      if (showDemo)
        '${DemoSessionContent.caption} — ${durationMinutes} min illustrative session (not your data)'
      else ...[
        '${_formatDateTime(session.startedAt)} → '
            '${_formatDateTime(session.endedAt ?? session.startedAt)}',
        '$activeMinutes min active',
        if (session.pauseCount > 0) '${session.pauseCount} pause(s)',
        if (session.endReason.isInterruption) session.endReason.label,
        if (session.areaCellId != null) 'Cell ${session.areaCellId}',
      ],
    ];
    final caption = parts.join(' · ');

    return Semantics(
      label: '$title${showDemo ? ' (demo content)' : ''}: '
          'average ${session.averageDb.toStringAsFixed(1)} dB relative, '
          'peak ${session.peakDb.toStringAsFixed(1)} dB relative, '
          '${session.hornCount} horn events, ${band.label}, '
          'uncalibrated estimate',
      container: true,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      showDemo ? 'Demo session (illustrative)' : title,
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  showDemo
                      ? const StatusChip(
                          label: AppStrings.demoLabel,
                          kind: StatusKind.pending,
                        )
                      : StatusChip(
                          label: session.isValid ? 'Valid' : 'Too short',
                          kind: session.isValid
                              ? StatusKind.verified
                              : StatusKind.pending,
                        ),
                ],
              ),
              const SizedBox(height: AppSpacing.xxs),
              Text(
                caption,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  NoiseBandBadge(band: band),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    '${activeMinutes} min active · ${session.sampleCount} samples',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.sm),
              LayoutBuilder(builder: (context, constraints) {
                final metrics = [
                  MetricCard(
                    label: 'Average',
                    value: '${session.averageDb.toStringAsFixed(1)} dB rel.',
                    semanticValue:
                        '${session.averageDb.toStringAsFixed(1)} dB relative average estimate',
                  ),
                  MetricCard(
                    label: 'Peak',
                    value: '${session.peakDb.toStringAsFixed(1)} dB rel.',
                    semanticValue:
                        '${session.peakDb.toStringAsFixed(1)} dB relative peak estimate',
                  ),
                  MetricCard(
                    label: 'Horn events',
                    value: '${session.hornCount}',
                  ),
                ];
                if (constraints.maxWidth > 420) {
                  return Row(
                    children: [
                      for (var i = 0; i < metrics.length; i++) ...[
                        Expanded(child: metrics[i]),
                        if (i != metrics.length - 1)
                          const SizedBox(width: AppSpacing.cardGap),
                      ],
                    ],
                  );
                }
                return Column(
                  children: [
                    for (var i = 0; i < metrics.length; i++) ...[
                      metrics[i],
                      if (i != metrics.length - 1)
                        const SizedBox(height: AppSpacing.cardGap),
                    ],
                  ],
                );
              }),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatDateTime(DateTime value) {
    final local = value.toLocal();
    final date = '${local.year}-${_two(local.month)}-${_two(local.day)}';
    final time = '${_two(local.hour)}:${_two(local.minute)}';
    return '$date $time';
  }

  static String _two(int value) => value.toString().padLeft(2, '0');
}
