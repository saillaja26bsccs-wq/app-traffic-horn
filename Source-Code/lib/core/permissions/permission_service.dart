import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import 'web_permissions_io.dart'
    if (dart.library.js_interop) 'web_permissions_web.dart' as web_perm;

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
/// On web (mobile & desktop browsers over HTTPS), queries the browser
/// Permissions API for status checks and triggers MediaDevices/Geolocation
/// prompts only on explicit user actions.
class PermissionService {
  const PermissionService();

  /// Last actionable error returned by a web permission prompt, if any.
  String? get lastWebError => kIsWeb ? web_perm.lastWebPermissionError : null;

  Future<PermissionStatus> microphoneStatus() => kIsWeb
      ? _safeStatus(web_perm.webMicrophoneStatus)
      : Permission.microphone.status;

  Future<PermissionStatus> requestMicrophone() => _safeStatus(
        () => kIsWeb
            ? web_perm.webRequestMicrophone()
            : Permission.microphone.request(),
      );

  Future<PermissionStatus> locationStatus() => kIsWeb
      ? _safeStatus(web_perm.webLocationStatus)
      : Permission.locationWhenInUse.status;

  Future<PermissionStatus> requestLocation() => _safeStatus(
        () => kIsWeb
            ? web_perm.webRequestLocation()
            : Permission.locationWhenInUse.request(),
      );

  Future<PermissionSnapshot> snapshot() async {
    if (kIsWeb) {
      return PermissionSnapshot(
        microphone: await _safeStatus(web_perm.webMicrophoneStatus),
        location: await _safeStatus(web_perm.webLocationStatus),
        webPreview: !web_perm.webPermissionsSupported,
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
      // Missing plugin or OS error: never fabricate a granted state.
      return PermissionStatus.denied;
    }
  }
}
