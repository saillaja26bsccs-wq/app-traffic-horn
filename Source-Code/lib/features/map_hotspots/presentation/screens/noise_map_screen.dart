import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/constants/app_icons.dart';
import '../../../../core/constants/app_spacing.dart';
import '../../../../core/constants/app_strings.dart';
import '../../../../core/map/honkless_interactive_map.dart';
import '../../../../core/map/honkless_map_models.dart';
import '../../../../core/permissions/permission_service.dart';
import '../../../../core/services/app_dependencies.dart';
import '../../../../core/theme/honkless_colors.dart';
import '../../../../core/utils/error_messaging.dart';
import '../../../../core/utils/utc_time_format.dart';
import '../../../../shared/widgets/cached_data_notice.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/loading_state.dart';
import '../../../../shared/widgets/noise_band_badge.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../../shared/widgets/warning_banner.dart';
import '../../../location/domain/repositories/location_repository.dart';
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
    this.permissionService,
    this.locationRepository,
    this.onOpenSettings,
    this.onOpenInsights,
    this.showMapTiles = true,
    this.tileUrlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  });

  final HotspotRepository? repository;
  final HotspotRepository? demoRepository;
  final MapSummaryCache? summaryCache;
  final PermissionService? permissionService;
  final LocationRepository? locationRepository;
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
  String? _mapsEngineMessage;
  MapUserLocation? _userLocation;
  bool _locating = false;
  bool _locationBlocked = false;
  String? _locationError;
  int _panVersion = 0;

  PermissionService get _permissionService {
    final injected = widget.permissionService;
    if (injected != null) return injected;
    try {
      return context.read<AppDependencies>().permissionService;
    } catch (_) {
      return const PermissionService();
    }
  }

  LocationRepository? get _locationRepository {
    final injected = widget.locationRepository;
    if (injected != null) return injected;
    try {
      return context.read<AppDependencies>().locationRepository;
    } catch (_) {
      return null;
    }
  }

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

  Future<void> _locateUser() async {
    if (_locating) return;
    final repo = _locationRepository;
    if (repo == null) {
      setState(() {
        _locationError = AppStrings.locationUnavailable;
      });
      return;
    }
    setState(() {
      _locating = true;
      _locationError = null;
      _locationBlocked = false;
    });
    try {
      final status = await _permissionService.requestLocation();
      if (!mounted) return;
      if (status.uiState != PermissionUiState.granted) {
        setState(() {
          _locating = false;
          _locationBlocked = status.uiState == PermissionUiState.blocked;
          _locationError = _permissionService.lastWebError ??
              switch (status.uiState) {
                PermissionUiState.blocked => AppStrings.locationBlocked,
                PermissionUiState.unavailable => AppStrings.locationUnavailable,
                PermissionUiState.needsRequest => AppStrings.locationDenied,
                PermissionUiState.granted => null,
              };
        });
        return;
      }
      final enabled = await repo.isServiceEnabled();
      if (!mounted) return;
      if (!enabled) {
        setState(() {
          _locating = false;
          _locationError = AppStrings.locationServicesOff;
        });
        return;
      }
      final point = await repo.getCurrentLocation();
      if (!mounted) return;
      if (point == null) {
        setState(() {
          _locating = false;
          _locationError = AppStrings.locationNoFix;
        });
        return;
      }
      setState(() {
        _locating = false;
        _locationError = null;
        _userLocation = MapUserLocation(
          latitude: point.latitude,
          longitude: point.longitude,
          accuracyMeters: point.accuracyMeters,
          timestamp: point.timestamp,
        );
        _panVersion++;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _locationError = '${AppStrings.locationUnavailable} ($error)';
      });
    }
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
        if (_mapsEngineMessage != null && _view == _MapView.map) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.info(
            title: 'Google Maps configuration',
            message: _mapsEngineMessage!,
            icon: AppIcons.info,
          ),
        ],
        if (_view == _MapView.map) ...[
          const SizedBox(height: AppSpacing.cardGap),
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonalIcon(
                onPressed: _locating ? null : _locateUser,
                icon: const Icon(AppIcons.location),
                label: Text(
                  _locating
                      ? 'Getting location…'
                      : _userLocation == null
                          ? 'Show my location'
                          : 'Update location',
                ),
              ),
              if (_userLocation != null)
                StatusChip(
                  label: 'My location: '
                      '${_userLocation!.latitude.toStringAsFixed(4)}, '
                      '${_userLocation!.longitude.toStringAsFixed(4)}'
                      '${_userLocation!.accuracyMeters != null ? ' (±${_userLocation!.accuracyMeters!.round()} m)' : ''}',
                  kind: StatusKind.verified,
                ),
            ],
          ),
          if (_locationError != null) ...[
            const SizedBox(height: AppSpacing.xs),
            WarningBanner.warning(
              title: 'Location permission or GPS',
              message: _locationError!,
              icon: AppIcons.locationOff,
            ),
            if (_locationBlocked && !kIsWeb)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  onPressed: _permissionService.openSettings,
                  icon: const Icon(AppIcons.settings),
                  label: const Text('Open device settings'),
                ),
              ),
          ],
          const SizedBox(height: AppSpacing.cardGap),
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
        else if (_hotspots.isEmpty) ...[
          if (_view == _MapView.map) ...[
            _MapPreviewCard(
              hotspots: const [],
              selectedId: null,
              userLocation: _userLocation,
              panVersion: _panVersion,
              showTiles: widget.showMapTiles,
              tileUrlTemplate: widget.tileUrlTemplate,
              onTileError: _onTileError,
              onEngineMessage: (msg) {
                if (!mounted || msg == _mapsEngineMessage) return;
                setState(() => _mapsEngineMessage = msg);
              },
              tileRetryVersion: _tileRetryVersion,
              onSelected: (_) {},
            ),
            const SizedBox(height: AppSpacing.cardGap),
          ],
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
            height: 260,
          ),
        ] else ...[
          if (_view == _MapView.map) ...[
            _MapPreviewCard(
              hotspots: _hotspots,
              selectedId: _selectedId,
              userLocation: _userLocation,
              panVersion: _panVersion,
              showTiles: widget.showMapTiles,
              tileUrlTemplate: widget.tileUrlTemplate,
              onTileError: _onTileError,
              onEngineMessage: (msg) {
                if (!mounted || msg == _mapsEngineMessage) return;
                setState(() => _mapsEngineMessage = msg);
              },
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

class _MapPreviewCard extends StatelessWidget {
  const _MapPreviewCard({
    required this.hotspots,
    required this.selectedId,
    required this.showTiles,
    required this.tileUrlTemplate,
    required this.onSelected,
    this.userLocation,
    this.panVersion = 0,
    this.onTileError,
    this.onEngineMessage,
    this.tileRetryVersion = 0,
  });

  final List<NoiseHotspot> hotspots;
  final String? selectedId;
  final MapUserLocation? userLocation;
  final int panVersion;
  final bool showTiles;
  final String tileUrlTemplate;
  final ValueChanged<String> onSelected;
  final ValueChanged<Object>? onTileError;
  final ValueChanged<String?>? onEngineMessage;
  final int tileRetryVersion;

  @override
  Widget build(BuildContext context) {
    final semantic = context.honklessColors;
    final theme = Theme.of(context);
    final double centerLat;
    final double centerLng;
    final double zoom;
    if (userLocation != null && hotspots.isEmpty) {
      centerLat = userLocation!.latitude;
      centerLng = userLocation!.longitude;
      zoom = 14;
    } else if (hotspots.isNotEmpty) {
      centerLat = hotspots.map((h) => h.latitude).reduce((a, b) => a + b) /
          hotspots.length;
      centerLng = hotspots.map((h) => h.longitude).reduce((a, b) => a + b) /
          hotspots.length;
      zoom = 12;
    } else {
      centerLat = 28.6139;
      centerLng = 77.2090;
      zoom = 11;
    }

    final circles = <MapCircleItem>[
      for (final hotspot in hotspots)
        MapCircleItem(
          id: hotspot.id,
          latitude: hotspot.latitude,
          longitude: hotspot.longitude,
          radiusMeters: 1100,
          fillColor: _bandColor(semantic, hotspot.averageDb),
          strokeColor: _bandColor(semantic, hotspot.averageDb),
          strokeWidth: hotspot.id == selectedId ? 4 : 2,
        ),
    ];

    final markers = <MapMarkerItem>[
      for (final hotspot in hotspots)
        MapMarkerItem(
          id: hotspot.id,
          latitude: hotspot.latitude,
          longitude: hotspot.longitude,
          title: 'Area ${hotspot.areaCellId} (${hotspot.origin.label})',
          snippet: '${hotspot.averageDb.toStringAsFixed(1)} dB rel. · '
              '${hotspot.sampleCount} samples · '
              '${hotspot.sessionCount} sessions · '
              '${hotspot.window.label} · '
              '${hotspot.confidence.label}. '
              'Updated ${UtcTimeFormat.format(hotspot.updatedAt)} UTC.',
          color: _bandColor(semantic, hotspot.averageDb),
          foregroundColor: _onBandColor(semantic, hotspot.averageDb),
          label: '${hotspot.sessionCount}',
          selected: hotspot.id == selectedId,
          semanticsLabel: 'Area ${hotspot.areaCellId}: '
              '${hotspot.averageDb.toStringAsFixed(1)} dB rel., '
              '${hotspot.sampleCount} samples, '
              '${hotspot.sessionCount} sessions, '
              '${hotspot.window.label} bucket, '
              '${hotspot.confidence.label}, '
              '${hotspot.origin.label}. '
              '${hotspot.confidence.description}',
        ),
    ];

    final boundsKey =
        '${hotspots.map((h) => h.id).join(',')}|pan:$panVersion|u:${userLocation?.latitude ?? ''},${userLocation?.longitude ?? ''}';

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            height: 340,
            child: RepaintBoundary(
              child: HonkLessInteractiveMap(
                centerLat: centerLat,
                centerLng: centerLng,
                zoom: zoom,
                minZoom: 3,
                maxZoom: 18,
                markers: markers,
                circles: circles,
                userLocation: userLocation,
                showTiles: showTiles,
                tileUrlTemplate: tileUrlTemplate,
                tileRetryVersion: tileRetryVersion,
                forcePanToUser: userLocation != null && panVersion > 0,
                boundsKey: boundsKey,
                onMarkerSelected: onSelected,
                onTileError: onTileError,
                onEngineMessage: onEngineMessage,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Text(
              'Blue dot = your current location · Circle ≈ 2.2 km broad area · '
              'Marker number = distinct sessions · Tap a marker to see sample '
              'count, time period and coverage.',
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
