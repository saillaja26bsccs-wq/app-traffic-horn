import '../../../core/models/model_validation.dart';
import '../../../core/services/offline_cache.dart';
import '../../../core/utils/utc_time_format.dart';
import '../domain/models/noise_hotspot.dart';
import '../domain/models/time_window.dart';

/// Identifies the exact source and time period a cached map/insights summary
/// belongs to. Real and illustrative summaries are never cached or replayed
/// under the same key.
enum MapSummaryScope {
  mapReal,
  mapDemo,
  insightsReal,
  insightsDemo,
}

/// A previously loaded summary of broad-area hotspots for one exact
/// [MapSummaryScope] and [TimeWindow], with its UTC last-updated time.
class CachedMapSummary {
  CachedMapSummary({
    required this.scope,
    required this.window,
    required this.hotspots,
    required this.cachedAt,
  }) {
    ModelValidation.enumValue(scope, 'scope', MapSummaryScope.values);
    ModelValidation.enumValue(window, 'window', TimeWindow.values);
    ModelValidation.check(
      hotspots.every((h) => h.window == window),
      'All cached hotspots must belong to the requested time window',
      code: 'window',
    );
    ModelValidation.check(
      hotspots.every(
        (h) => scope.name.endsWith('Demo')
            ? h.origin.isIllustrative
            : h.origin.isUserGenerated,
      ),
      'Cached hotspots must match their real/demo scope',
      code: 'scope',
    );
  }

  factory CachedMapSummary.fromMap(Map<String, Object?> map, {DateTime? cachedAt}) {
    final raw = map['hotspots'];
    if (raw is! List) {
      throw const FormatException('hotspots must be a list');
    }
    final hotspots = <NoiseHotspot>[
      for (final item in raw)
        NoiseHotspot.fromMap(ModelValidation.map(item, 'hotspots[]')),
    ];
    return CachedMapSummary(
      scope: ModelValidation.enumValue(
        map['scope'],
        'scope',
        MapSummaryScope.values,
      ),
      window: ModelValidation.enumValue(
        map['window'],
        'window',
        TimeWindow.values,
      ),
      hotspots: hotspots,
      cachedAt: cachedAt ?? ModelValidation.timestamp(map['cachedAt'], 'cachedAt'),
    );
  }

  final MapSummaryScope scope;
  final TimeWindow window;
  final List<NoiseHotspot> hotspots;
  final DateTime cachedAt;

  String get lastUpdatedLabel => UtcTimeFormat.label(cachedAt);

  bool matches({required MapSummaryScope scope, required TimeWindow window}) =>
      this.scope == scope && this.window == window;

  Map<String, Object?> toMap() => <String, Object?>{
        'scope': scope.name,
        'window': window.name,
        'cachedAt': cachedAt.toUtc().toIso8601String(),
        'hotspots': <Object?>[for (final hotspot in hotspots) hotspot.toMap()],
      };
}

/// Stores and retrieves cached broad-area summaries locally only.
///
/// A cache hit is returned only when [read] is called with the identical scope
/// and time window that was written. Callers must label the result with
/// [CachedMapSummary.lastUpdatedLabel] and state that it is not live data.
class MapSummaryCache {
  const MapSummaryCache(this._cache);

  final OfflineCache _cache;

  static String keyFor(MapSummaryScope scope, TimeWindow window) =>
      'map_summary:${scope.name}:${window.name}';

  Future<CachedMapSummary?> read(
    MapSummaryScope scope,
    TimeWindow window,
  ) async {
    final snapshot = await _cache.read(keyFor(scope, window));
    if (snapshot == null) return null;
    final parsed = CachedMapSummary.fromMap(
      snapshot.payload,
      cachedAt: snapshot.cachedAt,
    );
    if (!parsed.matches(scope: scope, window: window)) {
      throw const FormatException('Cached summary key/scope mismatch');
    }
    return parsed;
  }

  Future<void> write(
    MapSummaryScope scope,
    TimeWindow window,
    List<NoiseHotspot> hotspots, {
    DateTime? cachedAt,
  }) async {
    final summary = CachedMapSummary(
      scope: scope,
      window: window,
      hotspots: hotspots,
      cachedAt: (cachedAt ?? DateTime.now()).toUtc(),
    );
    await _cache.write(keyFor(scope, window), summary.toMap());
  }
}
