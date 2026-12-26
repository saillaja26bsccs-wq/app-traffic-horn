import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/constants/app_spacing.dart';
import '../../core/constants/noise_thresholds.dart';
import '../../core/theme/honkless_colors.dart';

/// Visualizes recent estimated dB samples as a compact sparkline.
///
/// The chart is purely visual; a single `Semantics` label announces the sample
/// count, latest estimate and range so the trend is accessible without color.
/// Band guide lines at 55 / 70 / 85 dB use the theme's semantic colors.
class SampleTrendChart extends StatelessWidget {
  const SampleTrendChart({
    super.key,
    required this.samples,
    this.isLive = true,
    this.height = 140,
  });

  final List<double> samples;
  final bool isLive;
  final double height;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.honklessColors;
    final title = isLive ? 'Live sample trend' : 'Paused sample trend';

    if (samples.isEmpty) {
      return Semantics(
        label: '$title: waiting for first estimated sample',
        container: true,
        child: SizedBox(
          height: height,
          child: Center(
            child: Text(
              'Waiting for the first estimated sample…',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    final min = samples.reduce(math.min);
    final max = samples.reduce(math.max);
    final latest = samples.last;

    return Semantics(
      label: '$title: ${samples.length} estimated samples, '
          'latest ${latest.toStringAsFixed(1)} decibels, '
          'range ${min.toStringAsFixed(1)} to ${max.toStringAsFixed(1)} decibels. '
          'Band guides at 55, 70 and 85 decibels.',
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: _SampleTrendPainterWidget(
              samples: samples,
              height: height,
              lineColor: isLive
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
              fillColor: (isLive
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant)
                  .withOpacity(0.12),
              gridColor: theme.colorScheme.outlineVariant,
              guideColors: [
                semantic.quiet,
                semantic.moderate,
                semantic.loud,
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.xxs),
          ExcludeSemantics(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'Oldest',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  'Guides: 55 / 70 / 85 dB',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  'Latest',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SampleTrendPainterWidget extends StatelessWidget {
  const _SampleTrendPainterWidget({
    required this.samples,
    required this.height,
    required this.lineColor,
    required this.fillColor,
    required this.gridColor,
    required this.guideColors,
  });

  final List<double> samples;
  final double height;
  final Color lineColor;
  final Color fillColor;
  final Color gridColor;
  final List<Color> guideColors;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: Size(double.infinity, height),
      painter: _SampleTrendPainter(
        samples: samples,
        lineColor: lineColor,
        fillColor: fillColor,
        gridColor: gridColor,
        guideColors: guideColors,
      ),
    );
  }
}

class _SampleTrendPainter extends CustomPainter {
  _SampleTrendPainter({
    required this.samples,
    required this.lineColor,
    required this.fillColor,
    required this.gridColor,
    required this.guideColors,
  });

  /// Fixed domain keeps the trend scale stable as samples arrive.
  static const double _maxDb = 110;

  final List<double> samples;
  final Color lineColor;
  final Color fillColor;
  final Color gridColor;
  final List<Color> guideColors;

  @override
  void paint(Canvas canvas, Size size) {
    const top = 8.0;
    final bottom = size.height - 8.0;
    final plotHeight = bottom - top;
    double yFor(double db) =>
        bottom - (db.clamp(0, _maxDb) / _maxDb) * plotHeight;

    final guides = <double>[
      NoiseThresholds.quietMaxDb,
      NoiseThresholds.moderateMaxDb,
      NoiseThresholds.loudMaxDb,
    ];
    for (var i = 0; i < guides.length; i++) {
      final y = yFor(guides[i]);
      final paint = Paint()
        ..color = guideColors[i].withOpacity(0.55)
        ..strokeWidth = 1;
      for (var x = 0.0; x < size.width; x += 12) {
        canvas.drawLine(
          Offset(x, y),
          Offset(math.min(x + 6, size.width), y),
          paint,
        );
      }
    }

    final baselinePaint = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    canvas.drawLine(Offset(0, bottom), Offset(size.width, bottom), baselinePaint);

    if (samples.isEmpty) return;

    final points = <Offset>[];
    if (samples.length == 1) {
      points.add(Offset(size.width / 2, yFor(samples.first)));
    } else {
      for (var i = 0; i < samples.length; i++) {
        final x = (i / (samples.length - 1)) * size.width;
        points.add(Offset(x, yFor(samples[i])));
      }
    }

    final fillPath = Path()
      ..moveTo(points.first.dx, bottom)
      ..lineTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      fillPath.lineTo(points[i].dx, points[i].dy);
    }
    fillPath
      ..lineTo(points.last.dx, bottom)
      ..close();
    canvas.drawPath(fillPath, Paint()..color = fillColor);

    final linePath = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      linePath.lineTo(points[i].dx, points[i].dy);
    }
    canvas.drawPath(
      linePath,
      Paint()
        ..color = lineColor
        ..strokeWidth = 2.5
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );

    final last = points.last;
    canvas.drawCircle(
      last,
      4,
      Paint()
        ..color = lineColor
        ..style = PaintingStyle.fill,
    );
  }

  @override
  bool shouldRepaint(covariant _SampleTrendPainter oldDelegate) =>
      oldDelegate.samples != samples ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.gridColor != gridColor;
}
