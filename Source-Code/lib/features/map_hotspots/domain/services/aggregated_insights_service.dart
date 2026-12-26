import '../../../../core/utils/geo_cell_utils.dart';
import '../models/aggregated_insight.dart';
import '../models/noise_hotspot.dart';
import '../models/time_window.dart';

/// Pure, aggregate-only service that builds broad-area hotspot trend insights.
///
/// Input is restricted to published [NoiseHotspot] aggregates and is projected
/// into [InsightBucket] values that carry only a coarse ~2.2 km area cell ID,
/// coarse time bucket and aggregate counts/levels. Session IDs, precise
/// coordinates, continuous paths and personal identifiers cannot pass through.
class AggregatedInsightsService {
  const AggregatedInsightsService();

  AggregatedInsights build(
    Iterable<NoiseHotspot> hotspots, {
    required TimeWindow window,
  }) {
    final buckets = <InsightBucket>[];
    for (final hotspot in hotspots) {
      // Defence in depth: only broad two-decimal cell IDs are accepted.
      if (!GeoCellUtils.isCoarseCellId(hotspot.areaCellId)) continue;
      buckets.add(InsightBucket.fromHotspot(hotspot));
    }
    return AggregatedInsights.fromBuckets(buckets, window: window);
  }
}
