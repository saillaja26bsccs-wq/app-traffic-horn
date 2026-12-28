import 'dart:convert';
import 'dart:js_interop';
import 'dart:ui_web' as ui_web;

import 'package:flutter/material.dart';
import 'package:web/web.dart' as web;

import 'honkless_map_models.dart';

@JS('HonkLessWeb.maps.loadGoogleMaps')
external JSPromise<JSString> _jsLoadGoogleMaps(
  JSString apiKey,
  JSFunction onAuthFailure,
);

@JS('HonkLessWeb.maps.updateMap')
external JSBoolean _jsUpdateMap(
  JSString containerId,
  JSString payloadJson,
  JSFunction onMarkerSelect,
);

@JS('HonkLessWeb.maps.destroyMap')
external void _jsDestroyMap(JSString containerId);

const String _envApiKey = String.fromEnvironment('GOOGLE_MAPS_API_KEY');

bool get isGoogleMapsWebSupported => true;

int _nextViewCounter = 0;

/// Real Google Maps JavaScript API view mounted in an [HtmlElementView].
///
/// API key lookup order:
/// 1. `--dart-define=GOOGLE_MAPS_API_KEY=...` (recommended for CI / Pages).
/// 2. `window.HONKLESS_GOOGLE_MAPS_API_KEY` set in `web/index.html`.
///
/// If no key is configured or Google Maps reports `gm_authFailure` / network
/// failure, calls [onStatusChanged] with `active: false` and an exact message
/// so the caller automatically displays the interactive OpenStreetMap fallback.
class HonkLessGoogleMapView extends StatefulWidget {
  const HonkLessGoogleMapView({
    super.key,
    required this.centerLat,
    required this.centerLng,
    required this.zoom,
    required this.markers,
    required this.circles,
    required this.onMarkerSelected,
    required this.onStatusChanged,
    this.userLocation,
    this.forcePanToUser = false,
    this.boundsKey = '',
  });

  final double centerLat;
  final double centerLng;
  final double zoom;
  final List<MapMarkerItem> markers;
  final List<MapCircleItem> circles;
  final MapUserLocation? userLocation;
  final bool forcePanToUser;
  final String boundsKey;
  final ValueChanged<String> onMarkerSelected;
  final ValueChanged<GoogleMapsEngineStatus> onStatusChanged;

  @override
  State<HonkLessGoogleMapView> createState() => _HonkLessGoogleMapViewState();
}

class _HonkLessGoogleMapViewState extends State<HonkLessGoogleMapView> {
  late final String _containerId = 'honkless-gmap-${++_nextViewCounter}';
  late final String _viewType = 'honkless-gmap-view-$_nextViewCounter';
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    ui_web.platformViewRegistry.registerViewFactory(_viewType, (int _) {
      final div = web.document.createElement('div') as web.HTMLDivElement;
      div.id = _containerId;
      div.style.width = '100%';
      div.style.height = '100%';
      div.style.border = '0';
      return div;
    });
    _initializeGoogleMaps();
  }

  Future<void> _initializeGoogleMaps() async {
    try {
      final onAuthFail = ((JSString message) {
        if (!mounted) return;
        setState(() {
          _ready = false;
          _failed = true;
        });
        widget.onStatusChanged(
          GoogleMapsEngineStatus(active: false, message: message.toDart),
        );
      }).toJS;

      final raw = (await _jsLoadGoogleMaps(
        _envApiKey.toJS,
        onAuthFail,
      ).toDart)
          .toDart;
      if (!mounted) return;
      final parsed = jsonDecode(raw) as Map<String, Object?>;
      if (parsed['ok'] == true) {
        setState(() {
          _ready = true;
          _failed = false;
        });
        widget.onStatusChanged(const GoogleMapsEngineStatus(active: true));
        WidgetsBinding.instance.addPostFrameCallback((_) => _syncMap());
      } else {
        setState(() {
          _ready = false;
          _failed = true;
        });
        widget.onStatusChanged(
          GoogleMapsEngineStatus(
            active: false,
            message: parsed['message']?.toString(),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _ready = false;
        _failed = true;
      });
      widget.onStatusChanged(
        GoogleMapsEngineStatus(
          active: false,
          message: 'Google Maps failed to initialize: $error',
        ),
      );
    }
  }

  @override
  void didUpdateWidget(HonkLessGoogleMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_ready) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncMap());
    }
  }

  void _syncMap() {
    if (!mounted || !_ready) return;
    final payload = <String, Object?>{
      'centerLat': widget.centerLat,
      'centerLng': widget.centerLng,
      'zoom': widget.zoom,
      'boundsKey': widget.boundsKey,
      'forcePanToUser': widget.forcePanToUser,
      'circles': <Map<String, Object?>>[
        for (final c in widget.circles)
          <String, Object?>{
            'id': c.id,
            'lat': c.latitude,
            'lng': c.longitude,
            'radiusMeters': c.radiusMeters,
            'fillColor': colorToHex(c.fillColor),
            'strokeColor': colorToHex(c.strokeColor),
            'fillOpacity': c.fillOpacity,
            'strokeWidth': c.strokeWidth,
          },
      ],
      'markers': <Map<String, Object?>>[
        for (final m in widget.markers)
          <String, Object?>{
            'id': m.id,
            'lat': m.latitude,
            'lng': m.longitude,
            'title': m.title,
            'snippet': m.snippet,
            'color': colorToHex(m.color),
            'labelColor': colorToHex(m.foregroundColor),
            'label': m.label,
            'selected': m.selected,
          },
      ],
      'userLocation': widget.userLocation == null
          ? null
          : <String, Object?>{
              'lat': widget.userLocation!.latitude,
              'lng': widget.userLocation!.longitude,
              'accuracyMeters': widget.userLocation!.accuracyMeters,
            },
    };
    final onSelect = ((JSString id) {
      if (!mounted) return;
      widget.onMarkerSelected(id.toDart);
    }).toJS;
    try {
      _jsUpdateMap(_containerId.toJS, jsonEncode(payload).toJS, onSelect);
    } catch (_) {}
  }

  @override
  void dispose() {
    try {
      _jsDestroyMap(_containerId.toJS);
    } catch (_) {}
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const SizedBox.shrink();
    return HtmlElementView(viewType: _viewType);
  }
}
