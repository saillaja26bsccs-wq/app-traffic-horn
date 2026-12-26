import '../../../../core/constants/noise_thresholds.dart';
import '../../../../core/models/record_origin.dart';
import '../../../monitoring/domain/models/noise_reading.dart';
import 'hotspot_confidence.dart';
import 'noise_hotspot.dart';
import 'time_window.dart';

/// Direction of an aggregate trend across coarse time buckets in one broad area.
///
/// Derived only from aggregates that each meet the minimum sample and
/// distinct-session thresholds. Never describes an individual driver, route or
/// single reading.
enum InsightTrend {
  rising,
  falling,
  steady,
  insufficient;

  String get label => switch (this) {
        InsightTrend.rising => 'Rising across periods',
        InsightTrend.falling => 'Falling across periods',
        InsightTrend.steady => 'Steady across periods',
        InsightTrend.insufficient => 'Insufficient trend data',
      };

  String get description => switch (this) {
        InsightTrend.rising =>
            'The aggregate average increased by at least '
                '${InsightConstants.trendDeltaDbRel.toStringAsFixed(1)} dB rel. '
                'between the earliest and latest qualifying coarse periods. '
                'Uncalibrated relative indication only.',
        InsightTrend.falling =>
            'The aggregate average decreased by at least '
                '${InsightConstants.trendDeltaDbRel.toStringAsFixed(1)} dB rel. '
                'between the earliest and latest qualifying coarse periods. '
                'Uncalibrated relative indication only.',
        InsightTrend.steady =>
            'Aggregate averages stayed within '
                '${InsightConstants.trendDeltaDbRel.toStringAsFixed(1)} dB rel. '
                'between the earliest and latest qualifying coarse periods. '
                'Uncalibrated relative indication only.',
        InsightTrend.insufficient =>
            'Fewer than two qualifying coarse periods with enough samples and '
                'distinct sessions; no trend direction is claimed.',
      };
}

/// One aggregate bucket for a broad ~2.2 km area and coarse time period.
///
/// Intentionally holds **no** session IDs, device/user identifiers, precise
/// coordinates, route sequences or individual timestamps — only [areaCellId],
/// coarse [windowStart]/[windowEnd] and aggregate counts/levels.
class InsightBucket {
  const InsightBucket({
    required this.areaCellId,
    required this.window,
    required this.windowStart,
    required this.windowEnd,
    required this.averageDb,
    required this.sampleCount,
    required this.sessionCount,
    required this.hornEvents,
    required this.origin,
  }) : assert(sampleCount > 0 && sessionCount > 0);

  factory InsightBucket.fromHotspot(NoiseHotspot hotspot) => InsightBucket(
        areaCellId: hotspot.areaCellId,
        window: hotspot.window,
        windowStart: hotspot.windowStart,
        windowEnd: hotspot.windowEnd,
        averageDb: hotspot.averageDb,
        sampleCount: hotspot.sampleCount,
        sessionCount: hotspot.sessionCount,
        hornEvents: hotspot.hornEvents,
        origin: hotspot.origin,
      );

  final String areaCellId;
  final TimeWindow window;
  final DateTime windowStart;
  final DateTime windowEnd;
  final double averageDb;
  final int sampleCount;
  final int sessionCount;
  final int hornEvents;
  final RecordOrigin origin;

  HotspotConfidence get confidence => HotspotConfidence.forAggregate(
        sampleCount: sampleCount,
        sessionCount: sessionCount,
      );

  bool get hasSufficientData => confidence.isEvidence;
  bool get isIllustrative => origin.isIllustrative;
  NoiseBand get band => NoiseBandX.fromDb(averageDb);

  String get coverageSummary =>
      '$sampleCount samples from $sessionCount distinct sessions · '
      '${(sampleCount * 100 ~/ HotspotConfidence.strongSampleTarget).clamp(0, 100)}% sample coverage · '
      '${(sessionCount * 100 ~/ HotspotConfidence.strongSessionTarget).clamp(0, 100)}% session coverage';

  String get periodLabel =>
      '${window.label} bucket · ${formatUtc(windowStart)} → '
      '${formatUtc(windowEnd)} UTC';

  /// 0..1 bar length for the uncalibrated [30, 110] dB rel. display range.
  double get levelFraction =>
      ((averageDb - 30) / 80).clamp(0.0, 1.0).toDouble();

  static String formatUtc(DateTime value) {
    final utc = value.toUtc();
    final two = (int n) => n.toString().padLeft(2, '0');
    return '${utc.year}-${two(utc.month)}-${two(utc.day)} '
        '${two(utc.hour)}:${two(utc.minute)}';
  }
}

/// Chronological aggregate buckets for one broad area, plus its trend label.
class AreaInsight {
  const AreaInsight({
    required this.areaCellId,
    required this.origin,
    required this.buckets,
    required this.trend,
  }) : assert(buckets.length > 0);

  final String areaCellId;
  final RecordOrigin origin;
  final List<InsightBucket> buckets;
  final InsightTrend trend;

  bool get isIllustrative => origin.isIllustrative;

  int get totalSamples =>
      buckets.fold<int>(0, (sum, bucket) => sum + bucket.sampleCount);

  int get totalSessionContributions =>
      buckets.fold<int>(0, (sum, bucket) => sum + bucket.sessionCount);

  int get totalHornEvents =>
      buckets.fold<int>(0, (sum, bucket) => sum + bucket.hornEvents);

  /// Sample-count-weighted aggregate average across coarse periods.
  double get averageDb =>
      buckets.fold<double>(0, (sum, b) => sum + b.averageDb * b.sampleCount) /
      totalSamples;

  NoiseBand get band => NoiseBandX.fromDb(averageDb);

  /// Confidence of the latest coarse period, describing coverage only.
  HotspotConfidence get latestConfidence => buckets.last.confidence;

  /// Coarse time span covered by this broad area's buckets.
  String get periodRangeLabel =>
      '${buckets.first.periodLabel} … ${buckets.last.periodLabel}';
}

/// Sort order for broad-area insight cards.
enum InsightSort {
  highestLevel,
  mostSamples,
  latestPeriod;

  String get label => switch (this) {
        InsightSort.highestLevel => 'Highest dB rel. average',
        InsightSort.mostSamples => 'Most samples',
        InsightSort.latestPeriod => 'Most recent period',
      };
}

/// Complete aggregate-only insights result for one coarse [TimeWindow].
class AggregatedInsights {
  const AggregatedInsights({
    required this.window,
    required this.buckets,
    required this.areas,
  });

  final TimeWindow window;
  final List<InsightBucket> buckets;
  final List<AreaInsight> areas;

  int get totalSamples =>
      buckets.fold<int>(0, (sum, bucket) => sum + bucket.sampleCount);

  int get totalSessionContributions =>
      buckets.fold<int>(0, (sum, bucket) => sum + bucket.sessionCount);

  int get publishedAreaCount => areas.length;

  int get highCoverageBucketCount => buckets
      .where((bucket) => bucket.confidence == HotspotConfidence.high)
      .length;

  double get overallAverageDb => totalSamples == 0
      ? 0
      : buckets.fold<double>(
              0,
              (sum, b) => sum + b.averageDb * b.sampleCount) /
          totalSamples;

  bool get isDemonstration =>
      buckets.isNotEmpty && buckets.every((bucket) => bucket.isIllustrative);

  /// Groups aggregate buckets by broad area and coarse period, computing each
  /// area's trend from qualifying earliest/latest buckets only.
  factory AggregatedInsights.fromBuckets(
    Iterable<InsightBucket> input, {
    required TimeWindow window,
  }) {
    final unique = <(String, DateTime, DateTime), InsightBucket>{};
    for (final bucket in input) {
      unique.putIfAbsent(
        (bucket.areaCellId, bucket.windowStart, bucket.windowEnd),
        () => bucket,
      );
    }
    final buckets = unique.values.toList()
      ..sort((a, b) {
        final byCell = a.areaCellId.compareTo(b.areaCellId);
        if (byCell != 0) return byCell;
        final byStart = a.windowStart.compareTo(b.windowStart);
        return byStart != 0
            ? byStart
            : a.windowEnd.compareTo(b.windowEnd);
      });
    final byArea = <String, List<InsightBucket>>{};
    for (final bucket in buckets) {
      (byArea[bucket.areaCellId] ??= <InsightBucket>[]).add(bucket);
    }
    final areas = <AreaInsight>[
      for (final entry in byArea.entries)
        AreaInsight(
          areaCellId: entry.key,
          origin: entry.value.first.origin,
          buckets: List<InsightBucket>.unmodifiable(entry.value),
          trend: _trendFor(entry.value),
        ),
    ]..sort((a, b) => a.areaCellId.compareTo(b.areaCellId));
    return AggregatedInsights(
      window: window,
      buckets: List<InsightBucket>.unmodifiable(buckets),
      areas: List<AreaInsight>.unmodifiable(areas),
    );
  }

  /// Returns a new aggregate-only insights result filtered by broad area,
  /// confidence coverage label, noise band and minimum sample count.
  ///
  /// Filtering never reintroduces session-level data or changes bucket values.
  AggregatedInsights filter({
    String? areaCellId,
    HotspotConfidence? confidence,
    NoiseBand? band,
    int minSamples = 0,
  }) =>
      AggregatedInsights.fromBuckets(
        <InsightBucket>[
          for (final bucket in buckets)
            if (areaCellId == null || bucket.areaCellId == areaCellId)
              if (confidence == null || bucket.confidence == confidence)
                if (band == null || bucket.band == band)
                  if (bucket.sampleCount >= minSamples) bucket,
        ],
        window: window,
      );

  /// All distinct broad area cell IDs, sorted for filter controls.
  List<String> get areaCellIds {
    final ids = <String>{for (final bucket in buckets) bucket.areaCellId}
        .toList()
      ..sort();
    return List<String>.unmodifiable(ids);
  }

  static InsightTrend _trendFor(List<InsightBucket> chronological) {
    if (chronological.length < InsightConstants.minBucketsForTrend) {
      return InsightTrend.insufficient;
    }
    final first = chronological.first;
    final last = chronological.last;
    if (!first.hasSufficientData || !last.hasSufficientData) {
      return InsightTrend.insufficient;
    }
    final delta = last.averageDb - first.averageDb;
    if (delta >= InsightConstants.trendDeltaDbRel) return InsightTrend.rising;
    if (delta <= -InsightConstants.trendDeltaDbRel) {
      return InsightTrend.falling;
    }
    return InsightTrend.steady;
  }
}
