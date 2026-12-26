import '../domain/models/location_models.dart';
import '../domain/repositories/location_repository.dart';

/// Chrome/web preview stub: GPS is unavailable, so no location is fabricated.
class WebLocationRepository implements LocationRepository {
  const WebLocationRepository();

  @override
  Future<bool> isServiceEnabled() async => false;

  @override
  Future<LocationPoint?> getCurrentLocation() async => null;
}

LocationRepository createLocationRepository() => const WebLocationRepository();
