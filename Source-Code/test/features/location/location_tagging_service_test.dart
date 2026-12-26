import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/permissions/permission_service.dart';
import 'package:honkless/core/utils/geo_cell_utils.dart';
import 'package:honkless/features/location/data/default_area_cell_mapper.dart';
import 'package:honkless/features/location/domain/models/location_models.dart';
import 'package:honkless/features/location/domain/repositories/location_repository.dart';
import 'package:honkless/features/location/domain/services/location_tagging_service.dart';
import 'package:permission_handler/permission_handler.dart';

class _FakePermissions extends PermissionService {
  _FakePermissions(this.status);

  final PermissionStatus status;
  int statusCalls = 0;
  int requestCalls = 0;

  @override
  Future<PermissionStatus> locationStatus() async {
    statusCalls++;
    return status;
  }

  @override
  Future<PermissionStatus> requestLocation() async {
    requestCalls++;
    return status;
  }
}

class _FakeLocationRepository implements LocationRepository {
  _FakeLocationRepository({this.enabled = true, this.fix});

  final bool enabled;
  final LocationPoint? fix;
  int serviceChecks = 0;
  int fixCalls = 0;

  @override
  Future<bool> isServiceEnabled() async {
    serviceChecks++;
    return enabled;
  }

  @override
  Future<LocationPoint?> getCurrentLocation() async {
    fixCalls++;
    return fix;
  }
}

void main() {
  final preciseFix = LocationPoint(
    latitude: 28.6139,
    longitude: 77.2090,
    accuracyMeters: 18,
    timestamp: DateTime.utc(2026, 12, 23, 10, 0),
  );

  test('maps a precise fix to a broad ~2.2 km cell before returning', () {
    final permissions = _FakePermissions(PermissionStatus.granted);
    final repository = _FakeLocationRepository(fix: preciseFix);
    final service = LocationTaggingService(
      permissions: permissions,
      repository: repository,
      mapper: const DefaultAreaCellMapper(),
    );

    final result = await service.tagCompletedSession();
    expect(result.outcome, LocationTaggingOutcome.tagged);
    expect(result.isTagged, isTrue);
    expect(result.cell?.id, GeoCellUtils.cellIdFor(28.6139, 77.2090));
    expect(result.cell?.id, '28.62_77.20');
    expect(result.cell?.centerLat, 28.62);
    expect(result.cell?.centerLng, 77.20);
    expect(permissions.statusCalls, 1);
    expect(permissions.requestCalls, 0);
    expect(repository.fixCalls, 1);
    expect(GeoCellUtils.isCoarseCellId(result.cell!.id), isTrue);
    expect(GeoCellUtils.isCoarseCellId('28.6139_77.2090'), isFalse);
  });

  test('never requests permission or reads position when not granted', () async {
    for (final status in [
      PermissionStatus.denied,
      PermissionStatus.permanentlyDenied,
      PermissionStatus.restricted,
      PermissionStatus.unknown,
    ]) {
      final permissions = _FakePermissions(status);
      final repository = _FakeLocationRepository(fix: preciseFix);
      final service = LocationTaggingService(
        permissions: permissions,
        repository: repository,
        mapper: const DefaultAreaCellMapper(),
      );

      final result = await service.tagCompletedSession();
      expect(result.isTagged, isFalse);
      expect(result.outcome, isNot(LocationTaggingOutcome.tagged));
      expect(permissions.requestCalls, 0);
      expect(repository.serviceChecks, 0);
      expect(repository.fixCalls, 0);
    }
  });

  test('granted permission without service or fix never fabricates a cell',
      () async {
    final disabled = LocationTaggingService(
      permissions: _FakePermissions(PermissionStatus.granted),
      repository: _FakeLocationRepository(enabled: false, fix: preciseFix),
      mapper: const DefaultAreaCellMapper(),
    );
    expect(
      (await disabled.tagCompletedSession()).outcome,
      LocationTaggingOutcome.serviceDisabled,
    );

    final noFix = LocationTaggingService(
      permissions: _FakePermissions(PermissionStatus.granted),
      repository: _FakeLocationRepository(),
      mapper: const DefaultAreaCellMapper(),
    );
    expect(
      (await noFix.tagCompletedSession()).outcome,
      LocationTaggingOutcome.noFix,
    );
  });
}
