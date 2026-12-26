import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

/// Simplified UI state derived from a platform [PermissionStatus].
enum PermissionUiState {
  granted,
  needsRequest,
  blocked,
  unavailable,
}

extension PermissionStatusX on PermissionStatus {
  PermissionUiState get uiState => switch (this) {
        PermissionStatus.granted => PermissionUiState.granted,
        PermissionStatus.denied ||
        PermissionStatus.limited ||
        PermissionStatus.provisional =>
          PermissionUiState.needsRequest,
        PermissionStatus.permanentlyDenied ||
        PermissionStatus.restricted =>
          PermissionUiState.blocked,
      };

  String get label => switch (uiState) {
        PermissionUiState.granted => 'Granted',
        PermissionUiState.needsRequest => 'Not granted',
        PermissionUiState.blocked => 'Blocked in settings',
        PermissionUiState.unavailable => 'Unavailable in browser preview',
      };
}

/// Current microphone and location permission state for the home screen.
class PermissionSnapshot {
  const PermissionSnapshot({
    required this.microphone,
    required this.location,
    this.webPreview = false,
  });

  final PermissionStatus microphone;
  final PermissionStatus location;
  final bool webPreview;
}

/// Central permission boundary. UI/controllers call this instead of plugin APIs.
/// On web (Chrome preview) all permissions report unavailable without throwing;
/// missing plugin implementations in tests also degrade to `denied`.
class PermissionService {
  const PermissionService();

  Future<PermissionStatus> microphoneStatus() => kIsWeb
      ? Future<PermissionStatus>.value(PermissionStatus.denied)
      : Permission.microphone.status;

  Future<PermissionStatus> requestMicrophone() => _safeStatus(
        () => kIsWeb
            ? Future<PermissionStatus>.value(PermissionStatus.denied)
            : Permission.microphone.request(),
      );

  Future<PermissionStatus> locationStatus() => kIsWeb
      ? Future<PermissionStatus>.value(PermissionStatus.denied)
      : Permission.locationWhenInUse.status;

  Future<PermissionStatus> requestLocation() => _safeStatus(
        () => kIsWeb
            ? Future<PermissionStatus>.value(PermissionStatus.denied)
            : Permission.locationWhenInUse.request(),
      );

  Future<PermissionSnapshot> snapshot() async {
    if (kIsWeb) {
      return const PermissionSnapshot(
        microphone: PermissionStatus.denied,
        location: PermissionStatus.denied,
        webPreview: true,
      );
    }
    return PermissionSnapshot(
      microphone: await _safeStatus(microphoneStatus),
      location: await _safeStatus(locationStatus),
    );
  }

  Future<bool> openSettings() =>
      kIsWeb ? Future<bool>.value(false) : openAppSettings();

  Future<PermissionStatus> _safeStatus(
    Future<PermissionStatus> Function() lookup,
  ) async {
    try {
      return await lookup();
    } catch (_) {
      // Missing plugin (web/tests) or OS error: never fabricate a granted state.
      return PermissionStatus.denied;
    }
  }
}
