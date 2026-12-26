import 'web_location_repository.dart'
    if (dart.library.io) 'geolocator_location_repository.dart' as impl;

import '../domain/repositories/location_repository.dart';

/// Selects the native geolocator adapter or the web preview stub.
LocationRepository createLocationRepository() => impl.createLocationRepository();
