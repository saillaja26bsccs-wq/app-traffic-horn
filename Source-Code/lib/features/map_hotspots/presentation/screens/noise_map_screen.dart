import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_icons.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/map/honkless_tile_layer.dart';
import '../../../../core/services/app_dependencies.dart';
import '../../../../core/theme/honkless_colors.dart';
import '../../../../core/utils/error_messaging.dart';
import '../../../../shared/widgets/cached_data_notice.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/loading_state.dart';
import '../../../../shared/widgets/noise_band_badge.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../../shared/widgets/warning_banner.dart';
import '../../../monitoring/domain/models/noise_reading.dart';
import '../../data/map_summary_cache.dart';
import '../../domain/models/hotspot_confidence.dart';
import '../../domain/models/noise_hotspot.dart';
import '../../domain/repositories/hotspot_repository.dart';

enum _MapView { map, list }

/// Displays aggregated broad-area noise indications from available data on a
/// map and in a list view, with sample count, time period, and
/// confidence/coverage information for every hotspot.
///
/// Illustrative demo/sample records are always marked as such, and no single
/// reading is ever presented as proof that a junction is noisy.
class NoiseMapScreen extends StatefulWidget {
  const NoiseMapScreen({
    super.key,
    this.repository,
    this.demoRepository,
    this.summaryCache,
    this.onOpenSettings,
    this.onOpenInsights,
    this.showMapTiles = true,
    this.tileUrlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  });

  final HotspotRepository? repository;
  final HotspotRepository? demoRepository;
  final MapSummaryCache? summaryCache;
  final VoidCallback? onOpenSettings;
  final VoidCallback? onOpenInsights;

  /// Set to false in widget tests to avoid network tile requests while still
  /// verifying the area overlays, markers and interactions.
  final bool showMapTiles;
  final String tileUrlTemplate;

  @override
  State<NoiseMapScreen> createState() => _NoiseMapScreenState();
}

class _NoiseMapScreenState extends State<NoiseMapScreen> {
  TimeWindow _window = TimeWindow.last24Hours;
  _MapView _view = _MapView.map;
  bool _showDemo = false;
  bool _loading = true;
  String? _error;
  List<NoiseHotspot> _hotspots = const [];
  String? _selectedId;
  int _loadGeneration = 0;
  CachedMapSummary? _cachedSummary;
  String? _liveLoadError;
  String? _tileError;
  int _tileRetryVersion = 0;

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
      ? MapSummaryScope.mapDemo
      : MapSummaryScope.mapReal;

  HotspotRepository _activeRepository() => _showDemo
      ? widget.demoRepository ??
          context.read<AppDependencies>().demoHotspotRepository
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
        _selectedId = hotspots.isEmpty ? null : hotspots.first.id;
        _loading = false;
      });
      // Best-effort offline snapshot of this exact source and time window.
      final cache = _summaryCache;
      if (cache != null) {
        try {
          await cache.write(scope, _window, hotspots);
        } catch (_) {
          // Cache writes must never erase or mislabel successfully loaded data.
        }
      }
    } catch (error) {
      final message =
          ErrorMessaging.dataLoad('aggregated hotspot areas', error);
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
          _selectedId =
              cachedHotspots.isEmpty ? null : cachedHotspots.first.id;
          _cachedSummary = cachedSummary;
          _liveLoadError = message;
          _error = null;
          _loading = false;
        });
      } else {
        setState(() {
          _hotspots = const [];
          _cachedSummary = null;
          _error = message;
          _loading = false;
        });
      }
    }
  }

  void _onTileError(Object error) {
    if (!mounted || _tileError != null) return;
    setState(() => _tileError = ErrorMessaging.mapTiles(error));
  }

  void _retryTiles() => setState(() {
        _tileError = null;
        _tileRetryVersion++;
      });

  void _selectWindow(TimeWindow window) {
    if (window == _window) return;
    setState(() => _window = window);
    _load();
  }

  void _toggleDemo() {
    setState(() => _showDemo = !_showDemo);
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final containsIllustrative =
        _hotspots.any((hotspot) => hotspot.origin.isIllustrative);
    final selected = _selectedHotspot;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      children: [
        const SectionHeader(
          title: 'Noise hotspots',
          subtitle: 'Aggregated broad-area indications from available data.',
        ),
        const SizedBox(height: AppSpacing.cardGap),
        const WarningBanner.warning(
          title: 'Not proof of a noisy junction',
          message: AppStrings.mapEvidenceNotice,
          icon: AppIcons.warning,
        ),
        if (widget.onOpenInsights != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          SizedBox(
            height: AppSpacing.minTouchTarget,
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: widget.onOpenInsights,
              icon: const Icon(AppIcons.history),
              label: const Text('View aggregated insights'),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.sectionGap),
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
          selected: <TimeWindow>{_window},
          onSelectionChanged: (selection) {
            if (selection.isNotEmpty) _selectWindow(selection.first);
          },
        ),
        const SizedBox(height: AppSpacing.cardGap),
        Row(
          children: [
            Expanded(
              child: SegmentedButton<_MapView>(
                style: ButtonStyle(
                  minimumSize: const WidgetStatePropertyAll<Size>(
                    Size(96, AppSpacing.minTouchTarget),
                  ),
                  textStyle: WidgetStatePropertyAll<TextStyle>(
                    theme.textTheme.labelLarge!,
                  ),
                ),
                segments: const [
                  ButtonSegment<_MapView>(
                    value: _MapView.map,
                    label: Text('Map'),
                    icon: Icon(AppIcons.map),
                  ),
                  ButtonSegment<_MapView>(
                    value: _MapView.list,
                    label: Text('List'),
                    icon: Icon(AppIcons.history),
                  ),
                ],
                selected: <_MapView>{_view},
                onSelectionChanged: (selection) {
                  if (selection.isNotEmpty) {
                    setState(() => _view = selection.first);
                  }
                },
              ),
            ),
          ],
        ),
        if (widget.demoRepository != null) ...[
          const SizedBox(height: AppSpacing.xs),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _toggleDemo,
              icon: Icon(
                _showDemo ? AppIcons.verified : AppIcons.info,
              ),
              label: Text(
                _showDemo ? 'Back to my data' : 'View illustrative demo areas',
              ),
            ),
          ),
        ],
        const SizedBox(height: AppSpacing.cardGap),
        if (_showDemo) ...[
          const WarningBanner.info(
            title: 'Illustrative demo areas',
            message: AppStrings.mapDemoNotice,
            icon: AppIcons.info,
          ),
          const SizedBox(height: AppSpacing.cardGap),
        ] else if (containsIllustrative) ...[
          WarningBanner.info(
            title: 'Illustrative records',
            message: AppStrings.sampleNotice,
            icon: AppIcons.info,
          ),
          const SizedBox(height: AppSpacing.cardGap),
        ],
        if (_cachedSummary != null && _liveLoadError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          CachedDataNotice(
            lastUpdatedLabel: _cachedSummary!.lastUpdatedLabel,
            explanation: '${AppStrings.offlineSummaryNotice} $_liveLoadError',
            onRetry: _load,
          ),
        ],
        if (_tileError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          TileUnavailableNotice(
            error: _tileError!,
            onRetryTiles: _retryTiles,
            onUseListView: _view == _MapView.map
                ? () => setState(() => _view = _MapView.list)
                : null,
          ),
        ],
        if (_loading)
          _stateCard(
            const LoadingState(message: 'Loading aggregated hotspots…'),
            height: 240,
          )
        else if (_error != null)
          _stateCard(
            EmptyState(
              icon: AppIcons.danger,
              title: 'Unable to load hotspots',
              message: _error!,
              actionLabel: 'Try again',
              onAction: _load,
            ),
            height: 280,
          )
        else if (_hotspots.isEmpty)
          _stateCard(
            EmptyState(
              icon: AppIcons.map,
              title: 'No aggregated areas yet',
              message: AppStrings.mapNoDataNotice,
              actionLabel: widget.demoRepository != null
                  ? 'View illustrative demo areas'
                  : widget.onOpenSettings != null
                      ? 'Open settings'
                      : null,
              onAction: widget.demoRepository != null
                  ? _toggleDemo
                  : widget.onOpenSettings,
            ),
            height: 320,
          )
        else ...[
          if (_view == _MapView.map) ...[
            _MapPreviewCard(
              hotspots: _hotspots,
              selectedId: _selectedId,
              showTiles: widget.showMapTiles,
              tileUrlTemplate: widget.tileUrlTemplate,
              onTileError: _onTileError,
              tileRetryVersion: _tileRetryVersion,
              onSelected: (id) => setState(() => _selectedId = id),
            ),
            const SizedBox(height: AppSpacing.cardGap),
            if (selected != null) _HotspotCard(
              hotspot: selected,
              isCached: _cachedSummary != null,
              cachedLabel: _cachedSummary?.lastUpdatedLabel,
            ),
          ] else
            Column(
              children: [
                for (var i = 0; i < _hotspots.length; i++) ...[
                  _HotspotCard(
                    hotspot: _hotspots[i],
                    isCached: _cachedSummary != null,
                    cachedLabel: _cachedSummary?.lastUpdatedLabel,
                  ),
                  if (i != _hotspots.length - 1)
                    const SizedBox(height: AppSpacing.cardGap),
                ],
              ],
            ),
        ],
      ],
    );
  }

  NoiseHotspot? get _selectedHotspot {
    if (_hotspots.isEmpty) return null;
    for (final hotspot in _hotspots) {
      if (hotspot.id == _selectedId) return hotspot;
    }
    return _hotspots.first;
  }

  Widget _stateCard(Widget child, {required double height}) => Card(
        margin: EdgeInsets.zero,
        child: SizedBox(height: height, child: child),
      );
}

class _MapPreviewCard extends StatefulWidget {
  const _MapPreviewCard({
    required this.hotspots,
    required this.selectedId,
    required this.showTiles,
    required this.tileUrlTemplate,
    required this.onSelected,
    this.onTileError,
    this.tileRetryVersion = 0,
  });

  final List<NoiseHotspot> hotspots;
  final String? selectedId;
  final bool showTiles;
  final String tileUrlTemplate;
  final ValueChanged<String> onSelected;
  final ValueChanged<Object>? onTileError;
  final int tileRetryVersion;

  @override
  State<_MapPreviewCard> createState() => _MapPreviewCardState();
}

/// Keeps the [TileLayer] widget instance stable across marker-selection
/// rebuilds so `flutter_map` does not re-create its tile cache or re-request
/// visible tiles when only the selected circle/marker changes. Switching to the
/// list view or leaving the screen unmounts this state and releases the tiles.
class _MapPreviewCardState extends State<_MapPreviewCard> {
  late ValueChanged<Object>? _tileErrorCallback = widget.onTileError;
  late TileLayer _tileLayer = _buildTileLayer();

  TileLayer _buildTileLayer() => HonkLessTileLayer.build(
        urlTemplate: widget.tileUrlTemplate,
        retryVersion: widget.tileRetryVersion,
        onError: (error) => _tileErrorCallback?.call(error),
      );

  @override
  void didUpdateWidget(_MapPreviewCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    _tileErrorCallback = widget.onTileError;
    if (oldWidget.showTiles != widget.showTiles ||
        oldWidget.tileUrlTemplate != widget.tileUrlTemplate ||
        oldWidget.tileRetryVersion != widget.tileRetryVersion) {
      _tileLayer = _buildTileLayer();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final semantic = context.honklessColors;
    final center = LatLng(
      widget.hotspots.map((h) => h.latitude).reduce((a, b) => a + b) /
          widget.hotspots.length,
      widget.hotspots.map((h) => h.longitude).reduce((a, b) => a + b) /
          widget.hotspots.length,
    );

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 320,
            child: RepaintBoundary(
              child: FlutterMap(
                options: MapOptions(
                  initialCenter: center,
                  initialZoom: 12,
                  minZoom: 9,
                  maxZoom: 17,
                ),
                children: [
                  if (widget.showTiles) _tileLayer,
                  CircleLayer(
                    circles: [
                      for (final hotspot in widget.hotspots)
                        CircleMarker(
                          point: LatLng(hotspot.latitude, hotspot.longitude),
                          // ~2.2 km diameter broad area cell.
                          radius: 1100,
                          color: _bandColor(semantic, hotspot.averageDb)
                              .withOpacity(0.28),
                          borderColor:
                              _bandColor(semantic, hotspot.averageDb),
                          borderStrokeWidth:
                              hotspot.id == widget.selectedId ? 4 : 2,
                        ),
                    ],
                  ),
                  MarkerLayer(
                    markers: [
                      for (final hotspot in widget.hotspots)
                        Marker(
                          point: LatLng(hotspot.latitude, hotspot.longitude),
                          width: AppSpacing.minTouchTarget,
                          height: AppSpacing.minTouchTarget,
                          child: Semantics(
                            button: true,
                            label: 'Area ${hotspot.areaCellId}: '
                                '${hotspot.averageDb.toStringAsFixed(1)} dB rel., '
                                '${hotspot.sampleCount} samples, '
                                '${hotspot.sessionCount} sessions, '
                                '${hotspot.window.label} bucket, '
                                '${hotspot.confidence.label}, '
                                '${hotspot.origin.label}. '
                                '${hotspot.confidence.description}',
                            child: GestureDetector(
                              onTap: () => widget.onSelected(hotspot.id),
                              child: Center(
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: _bandColor(
                                      semantic,
                                      hotspot.averageDb,
                                    ),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: theme.colorScheme.surface,
                                      width: 2,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    '${hotspot.sessionCount}',
                                    style:
                                        theme.textTheme.labelMedium?.copyWith(
                                      color: _onBandColor(
                                        semantic,
                                        hotspot.averageDb,
                                      ),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Text(
              'Circle ≈ 2.2 km broad area · Marker number = distinct sessions · '
              'Tap a marker to see sample count, time period and coverage. '
              'Areas are aggregated indications, not verified noisy junctions.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static Color _bandColor(HonkLessColors colors, double db) =>
      switch (NoiseBandX.fromDb(db)) {
        NoiseBand.quiet => colors.quiet,
        NoiseBand.moderate => colors.moderate,
        NoiseBand.loud => colors.loud,
        NoiseBand.veryLoud => colors.veryLoud,
      };

  static Color _onBandColor(HonkLessColors colors, double db) =>
      switch (NoiseBandX.fromDb(db)) {
        NoiseBand.quiet => colors.onQuiet,
        NoiseBand.moderate => colors.onModerate,
        NoiseBand.loud => colors.onLoud,
        NoiseBand.veryLoud => colors.onVeryLoud,
      };
}

class _HotspotCard extends StatelessWidget {
  const _HotspotCard({
    required this.hotspot,
    this.isCached = false,
    this.cachedLabel,
  });

  final NoiseHotspot hotspot;
  final bool isCached;
  final String? cachedLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final confidence = hotspot.confidence;
    final illustrative = hotspot.origin.isIllustrative;

    return Card(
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
                    'Area ${hotspot.areaCellId}',
                    style: theme.textTheme.titleMedium,
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
                if (illustrative) ...[
                  StatusChip(
                    label: hotspot.origin.label,
                    kind: StatusKind.pending,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                ],
                if (isCached) ...[
                  const StatusChip(
                    label: 'Cached',
                    kind: StatusKind.info,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                ],
                StatusChip(
                  label: confidence.label,
                  kind: illustrative || !confidence.isEvidence
                      ? StatusKind.pending
                      : StatusKind.verified,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.xs,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                NoiseBandBadge(band: NoiseBandX.fromDb(hotspot.averageDb)),
                Text(
                  '${hotspot.averageDb.toStringAsFixed(1)} dB rel. average · '
                  '${hotspot.sampleCount} samples · '
                  '${hotspot.sessionCount} sessions · '
                  '${hotspot.hornEvents} horn events',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Time period: ${hotspot.window.label} bucket · '
              '${_formatUtc(hotspot.windowStart)} → '
              '${_formatUtc(hotspot.windowEnd)} UTC',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Confidence / coverage: ${confidence.label} · '
              '${hotspot.coverageSummary}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (isCached && cachedLabel != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Cached summary · $cachedLabel · not live data.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(
              illustrative
                  ? '${hotspot.origin.label} data — not your measurements. '
                      '${confidence.description}'
                  : '${confidence.description} '
                      'Uncalibrated relative estimates; a single reading is '
                      'never proof of a noisy junction.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatUtc(DateTime value) {
    final utc = value.toUtc();
    final two = (int n) => n.toString().padLeft(2, '0');
    return '${utc.year}-${two(utc.month)}-${two(utc.day)} '
        '${two(utc.hour)}:${two(utc.minute)}';
  }
}
