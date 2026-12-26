import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_icons.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/services/app_dependencies.dart';
import '../../../../core/utils/error_messaging.dart';
import '../../../../shared/widgets/cached_data_notice.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/loading_state.dart';
import '../../../../shared/widgets/metric_card.dart';
import '../../../../shared/widgets/noise_band_badge.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../../shared/widgets/warning_banner.dart';
import '../../../monitoring/domain/models/noise_reading.dart';
import '../../data/map_summary_cache.dart';
import '../../domain/models/aggregated_insight.dart';
import '../../domain/models/hotspot_confidence.dart';
import '../../domain/models/noise_hotspot.dart';
import '../../domain/models/time_window.dart';
import '../../domain/repositories/hotspot_repository.dart';
import '../../domain/services/aggregated_insights_service.dart';

/// Aggregate-only insights view: broad-area hotspot trends by coarse time
/// period, with sample counts, distinct-session counts and coverage labels.
///
/// Only published [NoiseHotspot] aggregates are consumed and projected into
/// [InsightBucket] values, so personal identifiers, exact coordinates and user
/// paths are structurally excluded. Prototype figures are explicitly labelled
/// as **not** an official city noise survey.
class AggregatedInsightsScreen extends StatefulWidget {
  const AggregatedInsightsScreen({
    super.key,
    this.repository,
    this.demoRepository,
    this.summaryCache,
    this.onOpenSettings,
  });

  final HotspotRepository? repository;
  final HotspotRepository? demoRepository;
  final MapSummaryCache? summaryCache;
  final VoidCallback? onOpenSettings;

  @override
  State<AggregatedInsightsScreen> createState() =>
      _AggregatedInsightsScreenState();
}

class _AggregatedInsightsScreenState extends State<AggregatedInsightsScreen> {
  static const _confidenceOptions = <HotspotConfidence?>[
    null,
    HotspotConfidence.high,
    HotspotConfidence.moderate,
    HotspotConfidence.low,
  ];
  static const _bandOptions = <NoiseBand?>[
    null,
    NoiseBand.quiet,
    NoiseBand.moderate,
    NoiseBand.loud,
    NoiseBand.veryLoud,
  ];

  TimeWindow _window = TimeWindow.last24Hours;
  HotspotConfidence? _confidence;
  String? _areaCellId;
  NoiseBand? _band;
  InsightSort _sort = InsightSort.highestLevel;
  bool _showDemo = false;
  bool _loading = true;
  String? _error;
  List<NoiseHotspot> _hotspots = const [];
  AggregatedInsights? _insightsCache;
  int _loadGeneration = 0;
  CachedMapSummary? _cachedSummary;
  String? _liveLoadError;

  HotspotRepository get _repository =>
      widget.repository ?? context.read<AppDependencies>().hotspotRepository;

  MapSummaryCache? get _summaryCache {
    final injected = widget.summaryCache;
    if (injected != null) return injected;
    try {
      return context.read<AppDependencies>().mapSummaryCache;
    } catch (_) {
      // Standalone widget previews/tests may omit the composition root.
      return null;
    }
  }

  MapSummaryScope get _scope => _showDemo
      ? MapSummaryScope.insightsDemo
      : MapSummaryScope.insightsReal;

  HotspotRepository _activeRepository() => _showDemo
      ? widget.demoRepository ??
          context.read<AppDependencies>().demoInsightsRepository
      : _repository;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    final scope = _scope;
    setState(() {
      _loading = true;
      _error = null;
      _cachedSummary = null;
      _liveLoadError = null;
    });
    try {
      final hotspots = await _activeRepository().getHotspots(_window);
      if (!mounted || generation != _loadGeneration) return;
      setState(() {
        _hotspots = hotspots;
        _insightsCache = const AggregatedInsightsService().build(
          hotspots,
          window: _window,
        );
        _areaCellId = null;
        _loading = false;
      });
      final cache = _summaryCache;
      if (cache != null) {
        try {
          await cache.write(scope, _window, hotspots);
        } catch (_) {
          // Best-effort cache only.
        }
      }
    } catch (error) {
      final message =
          ErrorMessaging.dataLoad('aggregated insights', error);
      CachedMapSummary? cached;
      final cache = _summaryCache;
      if (cache != null) {
        try {
          cached = await cache.read(scope, _window);
        } catch (_) {
          cached = null;
        }
      }
      if (!mounted || generation != _loadGeneration) return;
      final cachedSummary = cached;
      if (cachedSummary != null) {
        final cachedHotspots = cachedSummary.hotspots;
        setState(() {
          _hotspots = cachedHotspots;
          _insightsCache = const AggregatedInsightsService().build(
            cachedHotspots,
            window: _window,
          );
          _areaCellId = null;
          _cachedSummary = cachedSummary;
          _liveLoadError = message;
          _error = null;
          _loading = false;
        });
      } else {
        setState(() {
          _hotspots = const [];
          _insightsCache = null;
          _error = message;
          _loading = false;
        });
      }
    }
  }

  void _selectWindow(TimeWindow window) {
    if (window == _window) return;
    setState(() => _window = window);
    _load();
  }

  void _toggleDemo() {
    setState(() => _showDemo = !_showDemo);
    _load();
  }

  void _clearFilters() => setState(() {
        _confidence = null;
        _areaCellId = null;
        _band = null;
      });

  /// Built once per load; filter/sort changes reuse this projection.
  AggregatedInsights get _insights =>
      _insightsCache ??
      const AggregatedInsightsService().build(_hotspots, window: _window);

  AggregatedInsights get _filteredInsights => _insights.filter(
        areaCellId: _areaCellId,
        confidence: _confidence,
        band: _band,
      );

  bool get _hasFilters =>
      _confidence != null || _areaCellId != null || _band != null;

  List<AreaInsight> get _sortedAreas {
    final areas = List<AreaInsight>.from(_filteredInsights.areas);
    switch (_sort) {
      case InsightSort.highestLevel:
        areas.sort((a, b) {
          final byDb = b.averageDb.compareTo(a.averageDb);
          return byDb != 0 ? byDb : a.areaCellId.compareTo(b.areaCellId);
        });
      case InsightSort.mostSamples:
        areas.sort((a, b) {
          final bySamples = b.totalSamples.compareTo(a.totalSamples);
          return bySamples != 0
              ? bySamples
              : a.areaCellId.compareTo(b.areaCellId);
        });
      case InsightSort.latestPeriod:
        areas.sort((a, b) {
          final byPeriod = b.buckets.last.windowStart
              .compareTo(a.buckets.last.windowStart);
          return byPeriod != 0
              ? byPeriod
              : a.areaCellId.compareTo(b.areaCellId);
        });
    }
    return areas;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final insights = _insights;
    final filtered = _filteredInsights;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      children: [
        const SectionHeader(
          title: 'Aggregated insights',
          subtitle: 'Broad-area hotspot trends by coarse time period. '
              'Aggregate counts only.',
        ),
        const SizedBox(height: AppSpacing.cardGap),
        const WarningBanner.warning(
          title: 'Not an official city noise survey',
          message: AppStrings.insightsNotOfficialSurvey,
          icon: AppIcons.warning,
        ),
        const SizedBox(height: AppSpacing.cardGap),
        const WarningBanner.info(
          title: 'No personal identifiers or exact paths',
          message: AppStrings.insightsPrivacyNotice,
          icon: AppIcons.privacy,
        ),
        if (widget.demoRepository != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          SizedBox(
            height: AppSpacing.minTouchTarget,
            child: OutlinedButton.icon(
              onPressed: _toggleDemo,
              icon: Icon(_showDemo ? AppIcons.verified : AppIcons.info),
              label: Text(
                _showDemo
                    ? 'Back to my aggregated data'
                    : 'View illustrative demo insights',
              ),
            ),
          ),
        ],
        if (_showDemo) ...[
          const SizedBox(height: AppSpacing.cardGap),
          const WarningBanner.info(
            title: 'Illustrative demo insights',
            message: AppStrings.insightsDemoNotice,
            icon: AppIcons.info,
          ),
        ],
        if (_cachedSummary != null && _liveLoadError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          CachedDataNotice(
            lastUpdatedLabel: _cachedSummary!.lastUpdatedLabel,
            explanation: '${AppStrings.offlineSummaryNotice} $_liveLoadError',
            onRetry: _load,
          ),
        ],
        const SizedBox(height: AppSpacing.sectionGap),
        Text('Filters', style: theme.textTheme.titleLarge),
        const SizedBox(height: AppSpacing.cardGap),
        _FiltersCard(
          window: _window,
          confidence: _confidence,
          band: _band,
          areaCellId: _areaCellId,
          areaCellIds: insights.areaCellIds,
          sort: _sort,
          hasFilters: _hasFilters,
          onWindowChanged: _selectWindow,
          onConfidenceChanged: (value) => setState(() => _confidence = value),
          onBandChanged: (value) => setState(() => _band = value),
          onAreaChanged: (value) => setState(() => _areaCellId = value),
          onSortChanged: (value) => setState(() => _sort = value),
          onClearFilters: _clearFilters,
        ),
        const SizedBox(height: AppSpacing.sectionGap),
        if (_loading)
          _stateCard(
            const LoadingState(message: 'Loading aggregated insights…'),
            height: 240,
          )
        else if (_error != null)
          _stateCard(
            EmptyState(
              icon: AppIcons.danger,
              title: 'Unable to load insights',
              message: _error!,
              actionLabel: 'Try again',
              onAction: _load,
            ),
            height: 360,
          )
        else if (_hotspots.isEmpty)
          _stateCard(
            EmptyState(
              icon: AppIcons.map,
              title: 'No aggregated insights yet',
              message: AppStrings.mapNoDataNotice,
              actionLabel: widget.demoRepository != null
                  ? 'View illustrative demo insights'
                  : widget.onOpenSettings != null
                      ? 'Open settings'
                      : null,
              onAction: widget.demoRepository != null
                  ? _toggleDemo
                  : widget.onOpenSettings,
            ),
            height: 340,
          )
        else if (filtered.buckets.isEmpty)
          _stateCard(
            EmptyState(
              icon: AppIcons.info,
              title: 'No insights match these filters',
              message: 'Try widening the confidence, noise band or broad area '
                  'filter. Aggregate counts never change when filtered.',
              actionLabel: 'Clear filters',
              onAction: _clearFilters,
            ),
            height: 300,
          )
        else ...[
          Text('Summary', style: theme.textTheme.titleLarge),
          const SizedBox(height: AppSpacing.cardGap),
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            childAspectRatio: 2.2,
            mainAxisSpacing: AppSpacing.cardGap,
            crossAxisSpacing: AppSpacing.cardGap,
            children: [
              MetricCard(
                label: 'Broad areas',
                value: '${filtered.publishedAreaCount}',
                icon: AppIcons.map,
              ),
              MetricCard(
                label: 'Coarse periods',
                value: '${filtered.buckets.length}',
                icon: AppIcons.history,
              ),
              MetricCard(
                label: 'Aggregate samples',
                value: '${filtered.totalSamples}',
                icon: AppIcons.info,
              ),
              MetricCard(
                label: 'Average level',
                value: '${filtered.overallAverageDb.toStringAsFixed(1)} dB rel.',
                icon: AppIcons.warning,
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sectionGap),
          Text(
            'Trends by broad area and time period',
            style: theme.textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.cardGap),
          for (final area in _sortedAreas) ...[
            _AreaTrendCard(
              area: area,
              isCached: _cachedSummary != null,
              cachedLabel: _cachedSummary?.lastUpdatedLabel,
            ),
            const SizedBox(height: AppSpacing.cardGap),
          ],
          const SizedBox(height: AppSpacing.sectionGap),
          const _AboutInsightsCard(),
        ],
      ],
    );
  }

  Widget _stateCard(Widget child, {required double height}) => Card(
        margin: EdgeInsets.zero,
        child: SizedBox(height: height, child: child),
      );
}

class _FiltersCard extends StatelessWidget {
  const _FiltersCard({
    required this.window,
    required this.confidence,
    required this.band,
    required this.areaCellId,
    required this.areaCellIds,
    required this.sort,
    required this.hasFilters,
    required this.onWindowChanged,
    required this.onConfidenceChanged,
    required this.onBandChanged,
    required this.onAreaChanged,
    required this.onSortChanged,
    required this.onClearFilters,
  });

  final TimeWindow window;
  final HotspotConfidence? confidence;
  final NoiseBand? band;
  final String? areaCellId;
  final List<String> areaCellIds;
  final InsightSort sort;
  final bool hasFilters;
  final ValueChanged<TimeWindow> onWindowChanged;
  final ValueChanged<HotspotConfidence?> onConfidenceChanged;
  final ValueChanged<NoiseBand?> onBandChanged;
  final ValueChanged<String?> onAreaChanged;
  final ValueChanged<InsightSort> onSortChanged;
  final VoidCallback onClearFilters;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Time period', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            SegmentedButton<TimeWindow>(
              style: ButtonStyle(
                minimumSize: const WidgetStatePropertyAll<Size>(
                  Size(96, AppSpacing.minTouchTarget),
                ),
                textStyle: WidgetStatePropertyAll<TextStyle>(
                  theme.textTheme.labelLarge!,
                ),
              ),
              segments: const [
                ButtonSegment<TimeWindow>(
                  value: TimeWindow.last24Hours,
                  label: Text('24 hours'),
                  icon: Icon(AppIcons.history),
                ),
                ButtonSegment<TimeWindow>(
                  value: TimeWindow.last7Days,
                  label: Text('7 days'),
                  icon: Icon(AppIcons.history),
                ),
              ],
              selected: <TimeWindow>{window},
              onSelectionChanged: (selection) {
                if (selection.isNotEmpty) onWindowChanged(selection.first);
              },
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Confidence / coverage label',
                style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            _FilterChipRow<HotspotConfidence?>(
              options: _AggregatedInsightsScreenState._confidenceOptions,
              selected: confidence,
              labelFor: (value) => value?.label ?? 'All coverage',
              onChanged: onConfidenceChanged,
            ),
            const SizedBox(height: AppSpacing.md),
            Text('Noise band (dB rel.)', style: theme.textTheme.titleMedium),
            const SizedBox(height: AppSpacing.xs),
            _FilterChipRow<NoiseBand?>(
              options: _AggregatedInsightsScreenState._bandOptions,
              selected: band,
              labelFor: (value) => value?.label ?? 'All bands',
              onChanged: onBandChanged,
            ),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<String?>(
              value: areaCellId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Broad area (~2.2 km cell)',
                border: OutlineInputBorder(),
              ),
              items: <DropdownMenuItem<String?>>[
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All broad areas'),
                ),
                for (final cellId in areaCellIds)
                  DropdownMenuItem<String?>(
                    value: cellId,
                    child: Text('Area $cellId'),
                  ),
              ],
              onChanged: onAreaChanged,
            ),
            const SizedBox(height: AppSpacing.md),
            DropdownButtonFormField<InsightSort>(
              value: sort,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Sort areas by',
                border: OutlineInputBorder(),
              ),
              items: <DropdownMenuItem<InsightSort>>[
                for (final option in InsightSort.values)
                  DropdownMenuItem<InsightSort>(
                    value: option,
                    child: Text(option.label),
                  ),
              ],
              onChanged: (value) {
                if (value != null) onSortChanged(value);
              },
            ),
            if (hasFilters) ...[
              const SizedBox(height: AppSpacing.xs),
              Align(
                alignment: Alignment.centerRight,
                child: SizedBox(
                  height: AppSpacing.minTouchTarget,
                  child: TextButton.icon(
                    onPressed: onClearFilters,
                    icon: const Icon(AppIcons.refresh),
                    label: const Text('Clear filters'),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _FilterChipRow<T> extends StatelessWidget {
  const _FilterChipRow({
    required this.options,
    required this.selected,
    required this.labelFor,
    required this.onChanged,
  });

  final List<T?> options;
  final T? selected;
  final String Function(T? value) labelFor;
  final ValueChanged<T?> onChanged;

  @override
  Widget build(BuildContext context) => Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: [
          for (final option in options)
            SizedBox(
              height: AppSpacing.minTouchTarget,
              child: FilterChip(
                label: Text(labelFor(option)),
                selected: selected == option,
                onSelected: (_) => onChanged(option),
              ),
            ),
        ],
      );
}

class _AreaTrendCard extends StatelessWidget {
  const _AreaTrendCard({
    required this.area,
    this.isCached = false,
    this.cachedLabel,
  });

  final AreaInsight area;
  final bool isCached;
  final String? cachedLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final illustrative = area.isIllustrative;
    final trendKind = switch (area.trend) {
      InsightTrend.rising => StatusKind.rejected,
      InsightTrend.falling => StatusKind.verified,
      InsightTrend.steady || InsightTrend.insufficient => StatusKind.info,
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Area ${area.areaCellId}',
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                NoiseBandBadge(band: area.band),
                StatusChip(
                  label: area.trend.label,
                  kind: trendKind,
                ),
                StatusChip(
                  label: area.latestConfidence.label,
                  kind: illustrative || !area.latestConfidence.isEvidence
                      ? StatusKind.pending
                      : StatusKind.verified,
                ),
                if (illustrative)
                  StatusChip(
                    label: AppStrings.demoLabel,
                    kind: StatusKind.pending,
                  ),
                if (isCached)
                  const StatusChip(
                    label: 'Cached',
                    kind: StatusKind.info,
                  ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(
              '${area.averageDb.toStringAsFixed(1)} dB rel. weighted average · '
              '${area.totalSamples} samples · '
              '${area.totalSessionContributions} distinct sessions · '
              '${area.totalHornEvents} horn events',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Time periods: ${area.periodRangeLabel}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Coverage: ${area.latestConfidence.label} · '
              '${area.buckets.last.coverageSummary}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (isCached && cachedLabel != null) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                'Cached summary · $cachedLabel · not live data.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(
              area.trend.description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            const Divider(height: 1),
            const SizedBox(height: AppSpacing.xs),
            for (var i = 0; i < area.buckets.length; i++) ...[
              _BucketTrendRow(bucket: area.buckets[i]),
              if (i != area.buckets.length - 1)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: AppSpacing.xs),
                  child: Divider(height: 1),
                ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(
              illustrative
                  ? '${AppStrings.insightsDemoNotice} '
                      '${area.latestConfidence.description}'
                  : '${area.latestConfidence.description} '
                      '${AppStrings.mapEvidenceNotice}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BucketTrendRow extends StatelessWidget {
  const _BucketTrendRow({required this.bucket});

  final InsightBucket bucket;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: '${bucket.periodLabel}: '
          '${bucket.averageDb.toStringAsFixed(1)} dB rel. average, '
          '${bucket.sampleCount} samples, ${bucket.sessionCount} sessions, '
          '${bucket.confidence.label}. ${bucket.coverageSummary}',
      container: true,
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    bucket.periodLabel,
                    style: theme.textTheme.bodyMedium,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                StatusChip(
                  label: bucket.confidence.label,
                  kind: bucket.isIllustrative || !bucket.hasSufficientData
                      ? StatusKind.pending
                      : StatusKind.verified,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xxs),
            LinearProgressIndicator(value: bucket.levelFraction),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              '${bucket.averageDb.toStringAsFixed(1)} dB rel. average · '
              '${bucket.sampleCount} samples · '
              '${bucket.sessionCount} sessions · '
              '${bucket.hornEvents} horn events · '
              '${bucket.coverageSummary}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AboutInsightsCard extends StatelessWidget {
  const _AboutInsightsCard();

  @override
  Widget build(BuildContext context) => const Card(
        margin: EdgeInsets.zero,
        child: ExpansionTile(
          leading: Icon(AppIcons.info),
          title: Text('About these insights'),
          subtitle: Text('Scope, data limits and privacy guarantees'),
          childrenPadding: EdgeInsets.all(AppSpacing.md),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _AboutRow(
              title: 'Not an official city noise survey',
              body: AppStrings.insightsNotOfficialSurvey,
            ),
            SizedBox(height: AppSpacing.md),
            _AboutRow(
              title: 'No personal identifiers or exact paths',
              body: AppStrings.insightsPrivacyNotice,
            ),
            SizedBox(height: AppSpacing.md),
            _AboutRow(
              title: 'Evidence and confidence',
              body: AppStrings.mapEvidenceNotice,
            ),
            SizedBox(height: AppSpacing.md),
            _AboutRow(
              title: 'Uncalibrated estimates',
              body: AppStrings.measurementDisclaimer,
            ),
            SizedBox(height: AppSpacing.md),
            _AboutRow(
              title: 'Illustrative demo insights',
              body: AppStrings.insightsDemoNotice,
            ),
          ],
        ),
      );
}

class _AboutRow extends StatelessWidget {
  const _AboutRow({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xxs),
        Text(body, style: theme.textTheme.bodyMedium),
      ],
    );
  }
}
