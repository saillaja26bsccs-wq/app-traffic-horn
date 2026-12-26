import '../models/location_models.dart';

abstract class LocationRepository {
  Future<bool> isServiceEnabled();
  Future<LocationPoint?> getCurrentLocation();
}

abstract class AreaCellMapper {
  AreaCell fromPoint(LocationPoint point);
}
