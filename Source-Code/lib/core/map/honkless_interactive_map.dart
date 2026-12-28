import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../constants/app_spacing.dart';
import 'google_maps_view_io.dart'
    if (dart.library.js_interop) 'google_maps_view_web.dart' as gmap;
import 'honkless_map_models.dart';
import 'honkless_tile_layer.dart';

/// Unified interactive map for HonkLess:
/// - On Web / mobile browsers with a valid Google Maps JavaScript API key,
///   renders a real interactive **Google Map**.
/// - If no API key is configured, authentication fails, or on non-web
///   platforms/tests, renders an interactive **OpenStreetMap (`flutter_map`)**
///   map with the exact same user location dot, accuracy circle, hotspot/zone
///   circles, and tappable markers.
class HonkLessInteractiveMap extends StatefulWidget {
  const HonkLessInteractiveMap({
    super.key,
    required this.centerLat,
    required this.centerLng,
    required this.zoom,
    required this.markers,
    required this.circles,
    required this.onMarkerSelected,
    this.userLocation,
    this.showTiles = true,
    this.tileUrlTemplate = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
    this.tileRetryVersion = 0,
    this.onTileError,
    this.onEngineMessage,
    this.minZoom = 9,
    this.maxZoom = 18,
    this.forcePanToUser = false,
    this.boundsKey = '',
  });

  final double centerLat;
  final double centerLng;
  final double zoom;
  final List<MapMarkerItem> markers;
  final List<MapCircleItem> circles;
  final MapUserLocation? userLocation;
  final bool showTiles;
  final String tileUrlTemplate;
  final int tileRetryVersion;
  final ValueChanged<String> onMarkerSelected;
  final ValueChanged<Object>? onTileError;
  final ValueChanged<String?>? onEngineMessage;
  final double minZoom;
  final double maxZoom;
  final bool forcePanToUser;
  final String boundsKey;

  @override
  State<HonkLessInteractiveMap> createState() => _HonkLessInteractiveMapState();
}

class _HonkLessInteractiveMapState extends State<HonkLessInteractiveMap> {
  final MapController _mapController = MapController();
  late ValueChanged<Object>? _tileErrorCallback = widget.onTileError;
  late TileLayer _tileLayer = _buildTileLayer();

  bool _googleMapsActive = false;
  bool _googleMapsUnavailable = !gmap.isGoogleMapsWebSupported;
  String? _lastBoundsKey;

  TileLayer _buildTileLayer() => HonkLessTileLayer.build(
        urlTemplate: widget.tileUrlTemplate,
        retryVersion: widget.tileRetryVersion,
        onError: (error) => _tileErrorCallback?.call(error),
      );

  @override
  void didUpdateWidget(HonkLessInteractiveMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    _tileErrorCallback = widget.onTileError;
    if (oldWidget.showTiles != widget.showTiles ||
        oldWidget.tileUrlTemplate != widget.tileUrlTemplate ||
        oldWidget.tileRetryVersion != widget.tileRetryVersion) {
      _tileLayer = _buildTileLayer();
    }
    if (!_googleMapsActive &&
        widget.boundsKey.isNotEmpty &&
        widget.boundsKey != _lastBoundsKey) {
      _lastBoundsKey = widget.boundsKey;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || _googleMapsActive) return;
        try {
          if (widget.forcePanToUser && widget.userLocation != null) {
            _mapController.move(
              LatLng(
                widget.userLocation!.latitude,
                widget.userLocation!.longitude,
              ),
              widget.zoom < 14 ? 14 : widget.zoom,
            );
          } else {
            _mapController.move(
              LatLng(widget.centerLat, widget.centerLng),
              widget.zoom,
            );
          }
        } catch (_) {}
      });
    }
  }

  void _handleGoogleStatus(GoogleMapsEngineStatus status) {
    if (!mounted) return;
    setState(() {
      _googleMapsActive = status.active;
      _googleMapsUnavailable = !status.active;
    });
    widget.onEngineMessage?.call(status.active ? null : status.message);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final useGoogle = gmap.isGoogleMapsWebSupported &&
        widget.showTiles &&
        !_googleMapsUnavailable;

    return Stack(
      children: [
        if (!useGoogle) _buildOpenStreetMap(theme),
        if (useGoogle)
          gmap.HonkLessGoogleMapView(
            centerLat: widget.centerLat,
            centerLng: widget.centerLng,
            zoom: widget.zoom,
            markers: widget.markers,
            circles: widget.circles,
            userLocation: widget.userLocation,
            forcePanToUser: widget.forcePanToUser,
            boundsKey: widget.boundsKey,
            onMarkerSelected: widget.onMarkerSelected,
            onStatusChanged: _handleGoogleStatus,
          ),
        Positioned(
          top: 8,
          right: 8,
          child: IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: theme.colorScheme.surface.withValues(alpha: 0.9),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: theme.colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                child: Text(
                  _googleMapsActive ? 'Google Maps' : 'OpenStreetMap',
                  style: theme.textTheme.labelSmall,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOpenStreetMap(ThemeData theme) {
    final userLoc = widget.userLocation;
    return FlutterMap(
      mapController: _mapController,
      options: MapOptions(
        initialCenter: LatLng(widget.centerLat, widget.centerLng),
        initialZoom: widget.zoom,
        minZoom: widget.minZoom,
        maxZoom: widget.maxZoom,
      ),
      children: [
        if (widget.showTiles) _tileLayer,
        CircleLayer(
          circles: [
            for (final c in widget.circles)
              CircleMarker(
                point: LatLng(c.latitude, c.longitude),
                radius: c.radiusMeters,
                useRadiusInMeter: true,
                color: c.fillColor.withValues(alpha: c.fillOpacity),
                borderColor: c.strokeColor,
                borderStrokeWidth: c.strokeWidth,
              ),
            if (userLoc != null &&
                userLoc.accuracyMeters != null &&
                userLoc.accuracyMeters! > 0)
              CircleMarker(
                point: LatLng(userLoc.latitude, userLoc.longitude),
                radius: userLoc.accuracyMeters!.clamp(10, 5000),
                useRadiusInMeter: true,
                color: const Color(0xFF1A73E8).withValues(alpha: 0.16),
                borderColor: const Color(0xFF1A73E8).withValues(alpha: 0.55),
                borderStrokeWidth: 1,
              ),
          ],
        ),
        MarkerLayer(
          markers: [
            for (final m in widget.markers)
              Marker(
                point: LatLng(m.latitude, m.longitude),
                width: AppSpacing.minTouchTarget,
                height: AppSpacing.minTouchTarget,
                child: Semantics(
                  button: true,
                  label: m.semanticsLabel ?? '${m.title}. ${m.snippet}',
                  child: GestureDetector(
                    onTap: () => widget.onMarkerSelected(m.id),
                    child: Center(
                      child: Container(
                        width: m.selected ? 34 : 28,
                        height: m.selected ? 34 : 28,
                        decoration: BoxDecoration(
                          color: m.color,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.colorScheme.surface,
                            width: m.selected ? 3 : 2,
                          ),
                        ),
                        alignment: Alignment.center,
                        child: m.icon != null
                            ? Icon(
                                m.icon,
                                color: m.foregroundColor,
                                size: AppSpacing.iconSmall,
                              )
                            : Text(
                                m.label ?? '',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: m.foregroundColor,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                      ),
                    ),
                  ),
                ),
              ),
            if (userLoc != null)
              Marker(
                point: LatLng(userLoc.latitude, userLoc.longitude),
                width: 28,
                height: 28,
                child: Semantics(
                  label: 'Your current location',
                  child: Center(
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: const Color(0xFF1A73E8),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 3),
                        boxShadow: const [
                          BoxShadow(
                            color: Colors.black26,
                            blurRadius: 4,
                            offset: Offset(0, 1),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
