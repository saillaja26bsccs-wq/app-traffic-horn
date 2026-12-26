import 'package:geolocator/geolocator.dart';

import '../domain/models/location_models.dart';
import '../domain/repositories/location_repository.dart';

/// Native one-shot adapter boundary for the `geolocator` plugin.
///
/// Privacy guardrails:
/// - Only [getCurrentLocation] is implemented: no position stream, no
///   continuous background tracking, no route or travel-history storage.
/// - Requests low accuracy to avoid fine GPS precision before quantization.
/// - Permission is checked/requested by the shared [PermissionService] at the
///   user's explicit action, never by this repository on app startup.
/// - The returned [LocationPoint] lives only in memory until
///   [AreaCellMapper] reduces it to a broad ~2.2 km area cell.
class GeolocatorLocationRepository implements LocationRepository {
  static const Duration positionTimeout = Duration(seconds: 8);

  @override
  Future<bool> isServiceEnabled() async {
    try {
      return await Geolocator.isLocationServiceEnabled();
    } catch (_) {
      return false;
    }
  }

  @override
  Future<LocationPoint?> getCurrentLocation() async {
    try {
      if (!await isServiceEnabled()) return null;
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.low,
          timeLimit: positionTimeout,
        ),
      );
      return LocationPoint(
        latitude: position.latitude,
        longitude: position.longitude,
        accuracyMeters: position.accuracy,
        timestamp: position.timestamp.toUtc(),
      );
    } catch (_) {
      // Never fabricate a position: missing fix means untagged session.
      return null;
    }
  }
}

LocationRepository createLocationRepository() => GeolocatorLocationRepository();
