import '../../../../core/permissions/permission_service.dart';
import '../models/location_models.dart';
import '../repositories/location_repository.dart';

/// Why a completed-session coarse-area tag succeeded or was skipped.
enum LocationTaggingOutcome {
  tagged,
  permissionNotGranted,
  blocked,
  unavailable,
  serviceDisabled,
  noFix,
}

/// Result of an optional, one-shot coarse-area lookup after a session ends.
class LocationTaggingResult {
  const LocationTaggingResult(this.outcome, {this.cell});

  final LocationTaggingOutcome outcome;
  final AreaCell? cell;

  bool get isTagged => cell != null;
}

/// Permissions-aware, one-shot coarse-area tagging for *completed* sessions.
///
/// Never prompts for permission, never opens a continuous position stream and
/// never stores a precise fix, route, home/work location or travel history.
/// OS permission is requested only by the UI on an explicit "Enable location"
/// action; this service checks the current status and performs at most one
/// low-accuracy lookup, immediately reducing it to a broad ~2.2 km area cell.
class LocationTaggingService {
  const LocationTaggingService({
    required this.permissions,
    required this.repository,
    required this.mapper,
  });

  final PermissionService permissions;
  final LocationRepository repository;
  final AreaCellMapper mapper;

  Future<LocationTaggingResult> tagCompletedSession() async {
    final status = await permissions.locationStatus();
    final state = status.uiState;
    if (state != PermissionUiState.granted) {
      return LocationTaggingResult(
        switch (state) {
          PermissionUiState.granted => LocationTaggingOutcome.tagged,
          PermissionUiState.needsRequest =>
            LocationTaggingOutcome.permissionNotGranted,
          PermissionUiState.blocked => LocationTaggingOutcome.blocked,
          PermissionUiState.unavailable => LocationTaggingOutcome.unavailable,
        },
      );
    }

    if (!await repository.isServiceEnabled()) {
      return const LocationTaggingResult(
        LocationTaggingOutcome.serviceDisabled,
      );
    }

    final point = await repository.getCurrentLocation();
    if (point == null) {
      return const LocationTaggingResult(LocationTaggingOutcome.noFix);
    }

    // Precision reduction happens before the precise point is discarded;
    // only `cell` (a broad, rounded area) is returned to the caller.
    final cell = mapper.fromPoint(point);
    return LocationTaggingResult(
      LocationTaggingOutcome.tagged,
      cell: cell,
    );
  }
}
