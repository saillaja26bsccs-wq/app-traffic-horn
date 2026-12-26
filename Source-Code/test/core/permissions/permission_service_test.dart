import 'package:flutter_test/flutter_test.dart';
import 'package:honkless/core/constants/app_strings.dart';
import 'package:honkless/core/permissions/permission_service.dart';
import 'package:permission_handler/permission_handler.dart';

/// Exercises [PermissionService.snapshot] deterministically without touching
/// the OS permission API, plus verifies the real boundary never fabricates
/// a granted state when the platform plugin is absent.
class _StubPermissionService extends PermissionService {
  _StubPermissionService(this.microphone, this.location);

  final PermissionStatus microphone;
  final PermissionStatus location;
  int microphoneStatusCalls = 0;
  int locationStatusCalls = 0;
  int requestCalls = 0;

  @override
  Future<PermissionStatus> microphoneStatus() async {
    microphoneStatusCalls++;
    return microphone;
  }

  @override
  Future<PermissionStatus> locationStatus() async {
    locationStatusCalls++;
    return location;
  }

  @override
  Future<PermissionStatus> requestMicrophone() async {
    requestCalls++;
    return microphone;
  }

  @override
  Future<PermissionStatus> requestLocation() async {
    requestCalls++;
    return location;
  }
}

void main() {
  group('PermissionStatusX — exhaustive state mapping', () {
    test('every platform status maps to one actionable UI state and label', () {
      final expected = <PermissionStatus, PermissionUiState>{
        PermissionStatus.granted: PermissionUiState.granted,
        PermissionStatus.denied: PermissionUiState.needsRequest,
        PermissionStatus.limited: PermissionUiState.needsRequest,
        PermissionStatus.permanentlyDenied: PermissionUiState.blocked,
        PermissionStatus.restricted: PermissionUiState.blocked,
        PermissionStatus.serviceDisabled: PermissionUiState.blocked,
        PermissionStatus.unknown: PermissionUiState.unavailable,
      };

      expect(
        PermissionStatus.values.map((s) => s.name).toSet(),
        expected.keys.map((s) => s.name).toSet(),
      );
      for (final entry in expected.entries) {
        expect(entry.key.uiState, entry.value, reason: entry.key.name);
        expect(entry.key.label, isNotEmpty, reason: entry.key.name);
      }

      expect(PermissionStatus.granted.label, 'Granted');
      expect(PermissionStatus.denied.label, 'Not granted');
      expect(PermissionStatus.limited.label, 'Not granted');
      expect(PermissionStatus.permanentlyDenied.label, 'Blocked in settings');
      expect(PermissionStatus.restricted.label, 'Blocked in settings');
      expect(PermissionStatus.serviceDisabled.label, 'Blocked in settings');
      expect(
        PermissionStatus.unknown.label,
        'Unavailable in browser preview',
      );
    });

    test('blocked and unavailable copy gives distinct actionable guidance', () {
      expect(AppStrings.microphoneDenied, contains('Start monitoring'));
      expect(AppStrings.microphoneBlocked, contains('device settings'));
      expect(AppStrings.microphoneUnavailable, contains('unavailable'));
      expect(AppStrings.locationDenied, contains('No GPS/location is being read'));
      expect(AppStrings.locationBlocked, contains('device settings'));
      expect(AppStrings.locationUnavailable, contains('unavailable'));
    });
  });

  group('PermissionSnapshot', () {
    test('holds both statuses and defaults to native preview', () {
      const snapshot = PermissionSnapshot(
        microphone: PermissionStatus.granted,
        location: PermissionStatus.denied,
      );
      expect(snapshot.microphone, PermissionStatus.granted);
      expect(snapshot.location, PermissionStatus.denied);
      expect(snapshot.webPreview, isFalse);

      const web = PermissionSnapshot(
        microphone: PermissionStatus.unknown,
        location: PermissionStatus.unknown,
        webPreview: true,
      );
      expect(web.webPreview, isTrue);
      expect(web.microphone.uiState, PermissionUiState.unavailable);
      expect(web.location.uiState, PermissionUiState.unavailable);
    });

    test('reads status for both permissions without ever requesting them',
        () async {
      const blocked = PermissionSnapshot(
        microphone: PermissionStatus.permanentlyDenied,
        location: PermissionStatus.serviceDisabled,
      );
      final service = _StubPermissionService(
        blocked.microphone,
        blocked.location,
      );

      final snapshot = await service.snapshot();
      expect(snapshot.microphone, PermissionStatus.permanentlyDenied);
      expect(snapshot.location, PermissionStatus.serviceDisabled);
      expect(snapshot.webPreview, isFalse);
      expect(service.microphoneStatusCalls, 1);
      expect(service.locationStatusCalls, 1);
      expect(service.requestCalls, 0);
      expect(snapshot.microphone.uiState, PermissionUiState.blocked);
      expect(snapshot.location.uiState, PermissionUiState.blocked);
    });

    test('granted microphone with denied location keeps features independent',
        () async {
      final service = _StubPermissionService(
        PermissionStatus.granted,
        PermissionStatus.denied,
      );

      final snapshot = await service.snapshot();
      expect(snapshot.microphone.uiState, PermissionUiState.granted);
      expect(snapshot.location.uiState, PermissionUiState.needsRequest);
      expect(service.requestCalls, 0);
    });
  });

  group('PermissionService platform boundary', () {
    test('snapshot completes without throwing and never fabricates granted',
        () async {
      const service = PermissionService();
      final snapshot = await service.snapshot();

      expect(snapshot.webPreview, isFalse);
      PermissionStatus directMicrophone;
      try {
        directMicrophone = await service.microphoneStatus();
      } catch (_) {
        directMicrophone = PermissionStatus.unknown;
      }
      if (directMicrophone == PermissionStatus.unknown) {
        expect(snapshot.microphone, PermissionStatus.unknown);
        expect(snapshot.microphone.uiState, PermissionUiState.unavailable);
      }

      // Status lookups must never request a permission or trigger an OS prompt.
      final before = snapshot;
      final second = await service.snapshot();
      expect(second.microphone, before.microphone);
      expect(second.location, before.location);
    });
  });
}
