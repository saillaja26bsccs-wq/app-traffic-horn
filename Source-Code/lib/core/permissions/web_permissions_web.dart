import 'dart:convert';
import 'dart:js_interop';

import 'package:permission_handler/permission_handler.dart';

@JS('HonkLessWeb.isSecureContext')
external JSBoolean _jsIsSecureContext();

@JS('HonkLessWeb.hasMediaDevices')
external JSBoolean _jsHasMediaDevices();

@JS('HonkLessWeb.hasGeolocation')
external JSBoolean _jsHasGeolocation();

@JS('HonkLessWeb.queryPermissionState')
external JSPromise<JSString> _jsQueryPermissionState(JSString name);

@JS('HonkLessWeb.audio.requestPermissionOnly')
external JSPromise<JSString> _jsRequestAudioPermissionOnly();

@JS('HonkLessWeb.location.getCurrentPosition')
external JSPromise<JSString> _jsGetCurrentPosition(
  JSBoolean highAccuracy,
  JSNumber timeoutMs,
);

String? _lastWebPermissionError;

bool get webPermissionsSupported {
  try {
    return _jsIsSecureContext().toDart &&
        (_jsHasMediaDevices().toDart || _jsHasGeolocation().toDart);
  } catch (_) {
    return false;
  }
}

String? get lastWebPermissionError => _lastWebPermissionError;

PermissionStatus _mapState(String state) => switch (state) {
      'granted' => PermissionStatus.granted,
      'blocked' || 'denied' => PermissionStatus.permanentlyDenied,
      _ => PermissionStatus.denied,
    };

Future<PermissionStatus> webMicrophoneStatus() async {
  try {
    if (!_jsIsSecureContext().toDart || !_jsHasMediaDevices().toDart) {
      return PermissionStatus.denied;
    }
    final state = (await _jsQueryPermissionState('microphone'.toJS).toDart).toDart;
    return switch (state) {
      'granted' => PermissionStatus.granted,
      'denied' => PermissionStatus.permanentlyDenied,
      _ => PermissionStatus.denied,
    };
  } catch (_) {
    return PermissionStatus.denied;
  }
}

Future<PermissionStatus> webRequestMicrophone() async {
  _lastWebPermissionError = null;
  try {
    final raw = (await _jsRequestAudioPermissionOnly().toDart).toDart;
    final map = jsonDecode(raw) as Map<String, Object?>;
    if (map['ok'] == true) {
      return PermissionStatus.granted;
    }
    final message = map['message']?.toString();
    _lastWebPermissionError =
        (message != null && message.isNotEmpty) ? message : null;
    final state = map['state']?.toString() ?? 'denied';
    return _mapState(state);
  } catch (error) {
    _lastWebPermissionError = 'Could not request microphone permission: $error';
    return PermissionStatus.denied;
  }
}

Future<PermissionStatus> webLocationStatus() async {
  try {
    if (!_jsIsSecureContext().toDart || !_jsHasGeolocation().toDart) {
      return PermissionStatus.denied;
    }
    final state = (await _jsQueryPermissionState('geolocation'.toJS).toDart).toDart;
    return switch (state) {
      'granted' => PermissionStatus.granted,
      'denied' => PermissionStatus.permanentlyDenied,
      _ => PermissionStatus.denied,
    };
  } catch (_) {
    return PermissionStatus.denied;
  }
}

Future<PermissionStatus> webRequestLocation() async {
  _lastWebPermissionError = null;
  try {
    final raw = (await _jsGetCurrentPosition(true.toJS, 12000.toJS).toDart).toDart;
    final map = jsonDecode(raw) as Map<String, Object?>;
    if (map['ok'] == true) {
      return PermissionStatus.granted;
    }
    final message = map['message']?.toString();
    _lastWebPermissionError =
        (message != null && message.isNotEmpty) ? message : null;
    final code = map['code']?.toString() ?? 'denied';
    return _mapState(code);
  } catch (error) {
    _lastWebPermissionError = 'Could not request location permission: $error';
    return PermissionStatus.denied;
  }
}
