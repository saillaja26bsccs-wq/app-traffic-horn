import 'package:flutter/material.dart';

import 'honkless_map_models.dart';

/// Non-web stub: on Android/VM tests, the caller renders OpenStreetMap
/// (`flutter_map`) directly until `google_maps_flutter` + native API key are
/// enabled.
class HonkLessGoogleMapView extends StatelessWidget {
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
  Widget build(BuildContext context) => const SizedBox.shrink();
}

bool get isGoogleMapsWebSupported => false;
