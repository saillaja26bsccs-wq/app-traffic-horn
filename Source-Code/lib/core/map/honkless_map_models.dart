import 'package:flutter/material.dart';

/// Pure representation of the user's current location on the map.
class MapUserLocation {
  const MapUserLocation({
    required this.latitude,
    required this.longitude,
    this.accuracyMeters,
    this.timestamp,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;
  final DateTime? timestamp;
}

/// Circle overlay rendered on both Google Maps and OpenStreetMap.
class MapCircleItem {
  const MapCircleItem({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.radiusMeters,
    required this.fillColor,
    required this.strokeColor,
    this.fillOpacity = 0.28,
    this.strokeWidth = 2,
  });

  final String id;
  final double latitude;
  final double longitude;
  final double radiusMeters;
  final Color fillColor;
  final Color strokeColor;
  final double fillOpacity;
  final double strokeWidth;
}

/// Marker rendered on both Google Maps and OpenStreetMap.
class MapMarkerItem {
  const MapMarkerItem({
    required this.id,
    required this.latitude,
    required this.longitude,
    required this.title,
    required this.snippet,
    required this.color,
    required this.foregroundColor,
    this.label,
    this.icon,
    this.selected = false,
    this.semanticsLabel,
  });

  final String id;
  final double latitude;
  final double longitude;
  final String title;
  final String snippet;
  final Color color;
  final Color foregroundColor;
  final String? label;
  final IconData? icon;
  final bool selected;
  final String? semanticsLabel;
}

/// Status of the Google Maps engine on the current platform/session.
class GoogleMapsEngineStatus {
  const GoogleMapsEngineStatus({
    required this.active,
    this.message,
  });

  final bool active;
  final String? message;
}

/// Formats a Flutter [Color] to `#RRGGBB` for the Google Maps JS API.
String colorToHex(Color color) {
  final rgb = color.toARGB32() & 0xFFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}
