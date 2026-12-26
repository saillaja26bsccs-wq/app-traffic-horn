import '../../../core/utils/geo_cell_utils.dart';
import '../domain/models/location_models.dart';
import '../domain/repositories/location_repository.dart';

/// Pure mapper: reduces a precise point to a broad, deterministic area cell.
/// The precise [LocationPoint] is never returned or retained.
class DefaultAreaCellMapper implements AreaCellMapper {
  const DefaultAreaCellMapper();

  @override
  AreaCell fromPoint(LocationPoint point) {
    final id = GeoCellUtils.cellIdFor(point.latitude, point.longitude);
    final center = GeoCellUtils.centerForCellId(id)!;
    return AreaCell(
      id: id,
      centerLat: center.lat,
      centerLng: center.lng,
    );
  }
}
