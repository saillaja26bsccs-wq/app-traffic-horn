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
import '../../../../core/utils/error_messaging.dart';
import '../../../../core/utils/utc_time_format.dart';
import '../../../../core/theme/honkless_colors.dart';
import '../../../../shared/widgets/cached_data_notice.dart';
import '../../../../shared/widgets/empty_state.dart';
import '../../../../shared/widgets/loading_state.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/status_chip.dart';
import '../../../../shared/widgets/warning_banner.dart';
import '../../../location/domain/repositories/location_repository.dart';
import '../../data/zone_guide_cache.dart';
import '../../domain/models/no_honking_zone.dart';
import '../../domain/models/saved_zone_bookmark.dart';
import '../../domain/repositories/saved_zone_repository.dart';
import '../../domain/repositories/zone_repository.dart';

enum _ZoneView { map, list }

/// Map and list interface for designated no-honking zones near hospitals,
/// schools and other relevant locations.
///
/// Only attributed, verified authority records are labelled Verified; seeded
/// entries are always labelled as demonstrations and assert no official
/// restrictions. Source and last-updated information is shown for every entry.
class ZonesScreen extends StatefulWidget {
  const ZonesScreen({
    super.key,
    this.repository,
    this.bookmarkRepository,
    this.guideCache,
    this.permissionService,
    this.locationRepository,
    this.onOpenSavedPlaces,
    this.showMapTiles = true,
    this.tileUrlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
  });

  final ZoneRepository? repository;
  final SavedZoneRepository? bookmarkRepository;
  final ZoneGuideCache? guideCache;
  final PermissionService? permissionService;
  final LocationRepository? locationRepository;
  final VoidCallback? onOpenSavedPlaces;
  final bool showMapTiles;
  final String tileUrlTemplate;

  @override
  State<ZonesScreen> createState() => _ZonesScreenState();
}

class _ZonesScreenState extends State<ZonesScreen> {
  List<NoHonkingZone> _zones = const [];
  bool _loading = true;
  String? _error;
  _ZoneView _view = _ZoneView.map;
  ZoneCategory? _category;
  String? _selectedId;
  Set<String> _bookmarkedIds = const <String>{};
  String? _bookmarkError;
  int _loadGeneration = 0;
  CachedZoneGuide? _cachedGuide;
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

  Future<void> _locateUser() async {
    if (_locating) return;
    final repo = _locationRepository;
    if (repo == null) {
      setState(() => _locationError = AppStrings.locationUnavailable);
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

  ZoneRepository get _repository =>
      widget.repository ?? context.read<AppDependencies>().zoneRepository;

  ZoneGuideCache? get _guideCache {
    final injected = widget.guideCache;
    if (injected != null) return injected;
    try {
      return context.read<AppDependencies>().zoneGuideCache;
    } catch (_) {
      // Standalone widget previews/tests may omit the composition root.
      return null;
    }
  }

  SavedZoneRepository? get _bookmarkRepository =>
      widget.bookmarkRepository ??
      (widget.repository == null
          ? context.read<AppDependencies>().savedZoneRepository
          : null);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final generation = ++_loadGeneration;
    setState(() {
      _loading = true;
      _error = null;
      _cachedGuide = null;
      _liveLoadError = null;
    });
    List<NoHonkingZone> zones = const [];
    CachedZoneGuide? cachedGuide;
    String? zonesError;
    try {
      zones = await _repository.listZones();
    } catch (error) {
      zonesError = ErrorMessaging.dataLoad('no-honking zones', error);
      final cache = _guideCache;
      if (cache != null) {
        try {
          cachedGuide = await cache.read();
        } catch (_) {
          cachedGuide = null;
        }
      }
      if (cachedGuide != null) {
        zones = cachedGuide.zones;
      }
    }
    Set<String> bookmarks = const <String>{};
    String? bookmarkError;
    try {
      final loaded = _bookmarkRepository == null
          ? const <SavedZoneBookmark>[]
          : await _bookmarkRepository!.listBookmarks();
      bookmarks = {for (final bookmark in loaded) bookmark.zoneId};
    } catch (error) {
      bookmarkError = ErrorMessaging.dataLoad('saved places', error);
    }
    if (!mounted || generation != _loadGeneration) return;
    setState(() {
      _zones = zones;
      _bookmarkedIds = bookmarks;
      _bookmarkError = bookmarkError;
      _selectedId = zones.isEmpty ? null : zones.first.id;
      _error = cachedGuide == null ? zonesError : null;
      _cachedGuide = cachedGuide;
      _liveLoadError = cachedGuide == null ? null : zonesError;
      _loading = false;
    });
    if (zonesError == null) {
      final cache = _guideCache;
      if (cache != null) {
        try {
          await cache.write(zones);
        } catch (_) {
          // Best-effort cache only; never mislabel successfully loaded data.
        }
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

  Future<void> _toggleBookmark(NoHonkingZone zone) async {
    final repository = _bookmarkRepository;
    if (repository == null) return;
    final isBookmarked = _bookmarkedIds.contains(zone.id);
    try {
      if (isBookmarked) {
        await repository.deleteBookmark(zone.id);
      } else {
        await repository.saveBookmark(
          SavedZoneBookmark(zoneId: zone.id),
        );
      }
      if (!mounted) return;
      final updated = <String>{..._bookmarkedIds};
      if (isBookmarked) {
        updated.remove(zone.id);
      } else {
        updated.add(zone.id);
      }
      setState(() {
        _bookmarkedIds = updated;
        _bookmarkError = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _bookmarkError =
            ErrorMessaging.localWrite('Updating saved places', error);
      });
    }
  }

  List<NoHonkingZone> get _filteredZones => _category == null
      ? _zones
      : _zones.where((zone) => zone.category == _category).toList();

  NoHonkingZone? get _selectedZone {
    final zones = _filteredZones;
    if (zones.isEmpty) return null;
    for (final zone in zones) {
      if (zone.id == _selectedId) return zone;
    }
    return zones.first;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filtered = _filteredZones;
    final selected = _selectedZone;

    return ListView(
      padding: const EdgeInsets.all(AppSpacing.screenPadding),
      children: [
        const SectionHeader(
          title: 'No-honking zones',
          subtitle: 'Designated areas near hospitals, schools and other relevant locations.',
        ),
        const SizedBox(height: AppSpacing.cardGap),
        const WarningBanner.warning(
          title: 'Informational only',
          message: AppStrings.zoneDisclaimer,
          icon: AppIcons.warning,
        ),
        if (widget.onOpenSavedPlaces != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          SizedBox(
            height: AppSpacing.minTouchTarget,
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: widget.onOpenSavedPlaces,
              icon: const Icon(AppIcons.otherLocation),
              label: const Text('View saved places'),
            ),
          ),
        ],
        if (_bookmarkError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.danger(
            title: 'Saved places not updated',
            message: _bookmarkError!,
            icon: AppIcons.danger,
          ),
        ],
        const SizedBox(height: AppSpacing.sectionGap),
        Text('Location type', style: theme.textTheme.titleMedium),
        const SizedBox(height: AppSpacing.xs),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            for (final entry in <ZoneCategory?, String>{
              null: 'All',
              ZoneCategory.hospital: 'Hospitals',
              ZoneCategory.school: 'Schools',
              ZoneCategory.other: 'Other',
            }.entries)
              SizedBox(
                height: AppSpacing.minTouchTarget,
                child: entry.key == _category
                    ? FilledButton(
                        onPressed: () => setState(() => _category = entry.key),
                        child: Text(entry.value),
                      )
                    : OutlinedButton(
                        onPressed: () => setState(() => _category = entry.key),
                        child: Text(entry.value),
                      ),
              ),
          ],
        ),
        const SizedBox(height: AppSpacing.cardGap),
        SegmentedButton<_ZoneView>(
          style: ButtonStyle(
            minimumSize: const WidgetStatePropertyAll<Size>(
              Size(96, AppSpacing.minTouchTarget),
            ),
            textStyle: WidgetStatePropertyAll<TextStyle>(
              theme.textTheme.labelLarge!,
            ),
          ),
          segments: const [
            ButtonSegment<_ZoneView>(
              value: _ZoneView.map,
              label: Text('Map'),
              icon: Icon(AppIcons.map),
            ),
            ButtonSegment<_ZoneView>(
              value: _ZoneView.list,
              label: Text('List'),
              icon: Icon(AppIcons.history),
            ),
          ],
          selected: <_ZoneView>{_view},
          onSelectionChanged: (selection) {
            if (selection.isNotEmpty) {
              setState(() => _view = selection.first);
            }
          },
        ),
        const SizedBox(height: AppSpacing.cardGap),
        if (_zones.any((zone) => zone.isDemonstration)) ...[
          const WarningBanner.info(
            title: 'Demonstration entries',
            message: AppStrings.zoneDemoNotice,
            icon: AppIcons.info,
          ),
          const SizedBox(height: AppSpacing.cardGap),
        ],
        if (_cachedGuide != null && _liveLoadError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          CachedDataNotice(
            title: 'Cached zone guide · not live',
            lastUpdatedLabel: _cachedGuide!.lastUpdatedLabel,
            explanation:
                '${AppStrings.offlineZoneGuideNotice} $_liveLoadError',
            onRetry: _load,
          ),
        ],
        if (_tileError != null) ...[
          const SizedBox(height: AppSpacing.cardGap),
          TileUnavailableNotice(
            error: _tileError!,
            onRetryTiles: _retryTiles,
            onUseListView: _view == _ZoneView.map
                ? () => setState(() => _view = _ZoneView.list)
                : null,
          ),
        ],
        if (_mapsEngineMessage != null && _view == _ZoneView.map) ...[
          const SizedBox(height: AppSpacing.cardGap),
          WarningBanner.info(
            title: 'Google Maps configuration',
            message: _mapsEngineMessage!,
            icon: AppIcons.info,
          ),
        ],
        if (_view == _ZoneView.map) ...[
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
                      '${_userLocation!.longitude.toStringAsFixed(4)}',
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
            const LoadingState(message: 'Loading no-honking zones…'),
            height: 220,
          )
        else if (_error != null)
          _stateCard(
            EmptyState(
              icon: AppIcons.danger,
              title: 'Unable to load zones',
              message: _error!,
              actionLabel: 'Try again',
              onAction: _load,
            ),
            height: 280,
          )
        else if (filtered.isEmpty)
          _stateCard(
            EmptyState(
              icon: AppIcons.zones,
              title: 'No zones listed',
              message: _category == null
                  ? 'Verified no-honking zones from attributed official sources '
                      'will appear here when available. Always follow posted '
                      'signs and local laws.'
                  : 'No entries for this location type. Choose All to see other '
                      'categories, and always follow posted signs and local laws.',
              actionLabel: _category == null ? null : 'Show all',
              onAction: _category == null ? null : () => setState(() => _category = null),
            ),
            height: 260,
          )
        else ...[
          if (_view == _ZoneView.map) ...[
            _ZoneMapCard(
              zones: filtered,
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
            if (selected != null) _ZoneCard(
              zone: selected,
              isBookmarked: _bookmarkedIds.contains(selected.id),
              bookmarkEnabled: _bookmarkRepository != null,
              isCached: _cachedGuide != null,
              cachedLabel: _cachedGuide?.lastUpdatedLabel,
              onToggleBookmark: () => _toggleBookmark(selected),
            ),
          ] else
            Column(
              children: [
                for (var i = 0; i < filtered.length; i++) ...[
                  _ZoneCard(
                    zone: filtered[i],
                    isBookmarked: _bookmarkedIds.contains(filtered[i].id),
                    bookmarkEnabled: _bookmarkRepository != null,
                    isCached: _cachedGuide != null,
                    cachedLabel: _cachedGuide?.lastUpdatedLabel,
                    onToggleBookmark: () => _toggleBookmark(filtered[i]),
                  ),
                  if (i != filtered.length - 1)
                    const SizedBox(height: AppSpacing.cardGap),
                ],
              ],
            ),
        ],
      ],
    );
  }

  Widget _stateCard(Widget child, {required double height}) => Card(
        margin: EdgeInsets.zero,
        child: SizedBox(height: height, child: child),
      );
}

class _ZoneMapCard extends StatelessWidget {
  const _ZoneMapCard({
    required this.zones,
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

  final List<NoHonkingZone> zones;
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
    final theme = Theme.of(context);
    final semantic = context.honklessColors;
    final centerLat = zones.map((z) => z.latitude).reduce((a, b) => a + b) /
        zones.length;
    final centerLng = zones.map((z) => z.longitude).reduce((a, b) => a + b) /
        zones.length;

    final circles = <MapCircleItem>[
      for (final zone in zones)
        MapCircleItem(
          id: zone.id,
          latitude: zone.latitude,
          longitude: zone.longitude,
          radiusMeters: zone.radiusMeters,
          fillColor: _statusColor(semantic, zone.status),
          strokeColor: _statusColor(semantic, zone.status),
          strokeWidth: zone.id == selectedId ? 4 : 2,
        ),
    ];

    final markers = <MapMarkerItem>[
      for (final zone in zones)
        MapMarkerItem(
          id: zone.id,
          latitude: zone.latitude,
          longitude: zone.longitude,
          title: zone.name,
          snippet: '${zone.category.label} · ${zone.status.name} · '
              '${zone.source} · Updated ${UtcTimeFormat.format(zone.updatedAt)} UTC.',
          color: _statusColor(semantic, zone.status),
          foregroundColor: _statusForeground(semantic, zone.status),
          icon: _categoryIcon(zone.category),
          selected: zone.id == selectedId,
          semanticsLabel: '${zone.name}, ${zone.category.label}, '
              '${zone.status.name}, ${zone.source}, '
              'last updated ${UtcTimeFormat.format(zone.updatedAt)} UTC. '
              '${zone.isDemonstration ? 'Demonstration only, not an official restriction. ' : ''}'
              '${AppStrings.zoneDisclaimer}',
        ),
    ];

    final boundsKey =
        '${zones.map((z) => z.id).join(',')}|pan:$panVersion|u:${userLocation?.latitude ?? ''},${userLocation?.longitude ?? ''}';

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
                zoom: 14,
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
              'Blue dot = your current location · Circle shows the stated zone '
              'radius · Tap a marker for source, last updated and status.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  static IconData _categoryIcon(ZoneCategory category) => switch (category) {
        ZoneCategory.hospital => AppIcons.hospital,
        ZoneCategory.school => AppIcons.school,
        ZoneCategory.other => AppIcons.otherLocation,
      };

  static Color _statusColor(HonkLessColors semantic, ZoneStatus status) =>
      switch (status) {
        ZoneStatus.verified => semantic.verified,
        ZoneStatus.pending => semantic.pending,
        ZoneStatus.rejected => semantic.rejected,
      };

  static Color _statusForeground(HonkLessColors semantic, ZoneStatus status) =>
      switch (status) {
        ZoneStatus.verified => semantic.onVerified,
        ZoneStatus.pending => semantic.onPending,
        ZoneStatus.rejected => semantic.onRejected,
      };
}

class _ZoneCard extends StatelessWidget {
  const _ZoneCard({
    required this.zone,
    this.isBookmarked = false,
    this.bookmarkEnabled = false,
    this.isCached = false,
    this.cachedLabel,
    this.onToggleBookmark,
  });

  final NoHonkingZone zone;
  final bool isBookmarked;
  final bool bookmarkEnabled;
  final bool isCached;
  final String? cachedLabel;
  final VoidCallback? onToggleBookmark;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (icon, chipKind, label) = switch (zone.status) {
      ZoneStatus.verified => (
          AppIcons.verified,
          StatusKind.verified,
          'Verified',
        ),
      ZoneStatus.pending => (
          AppIcons.pending,
          StatusKind.pending,
          'Pending',
        ),
      ZoneStatus.rejected => (
          AppIcons.rejected,
          StatusKind.rejected,
          'Rejected',
        ),
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: Theme.of(context).colorScheme.primary),
                const SizedBox(width: AppSpacing.xs),
                Expanded(
                  child: Text(
                    zone.name,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.xs),
            Wrap(
              spacing: AppSpacing.xs,
              runSpacing: AppSpacing.xs,
              children: [
                StatusChip(
                  label: zone.category.label,
                  kind: StatusKind.info,
                ),
                if (zone.isDemonstration)
                  StatusChip(
                    label: zone.origin.label,
                    kind: StatusKind.pending,
                  ),
                if (isCached)
                  const StatusChip(
                    label: 'Cached',
                    kind: StatusKind.info,
                  ),
                StatusChip(label: label, kind: chipKind),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            Text(zone.ruleText, style: theme.textTheme.bodyMedium),
            if (zone.effectiveHours != null &&
                zone.effectiveHours!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                'Hours: ${zone.effectiveHours}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Source: ${zone.source}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            Text(
              'Last updated: ${_formatUtc(zone.updatedAt)} UTC · '
              'Radius: ${zone.radiusMeters.round()} m',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (zone.verifier != null && zone.verifiedAt != null)
              Text(
                'Verified by ${zone.verifier} on '
                '${_formatUtc(zone.verifiedAt!)} UTC',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            if (isCached && cachedLabel != null) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Cached guide · $cachedLabel · not live zone data.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (zone.isDemonstration) ...[
              const SizedBox(height: AppSpacing.xs),
              Text(
                'Demonstration entry — not an official no-honking restriction.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            if (bookmarkEnabled && onToggleBookmark != null) ...[
              const SizedBox(height: AppSpacing.sm),
              SizedBox(
                height: AppSpacing.minTouchTarget,
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: onToggleBookmark,
                  icon: Icon(
                    isBookmarked ? AppIcons.check : AppIcons.bookmark,
                  ),
                  label: Text(
                    isBookmarked ? 'Saved place · remove' : 'Save place',
                  ),
                ),
              ),
            ],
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
