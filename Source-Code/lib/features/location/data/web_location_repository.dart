import 'dart:convert';
import 'dart:js_interop';

import '../domain/models/location_models.dart';
import '../domain/repositories/location_repository.dart';

@JS('HonkLessWeb.isSecureContext')
external JSBoolean _jsIsSecureContext();

@JS('HonkLessWeb.hasGeolocation')
external JSBoolean _jsHasGeolocation();

@JS('HonkLessWeb.location.getCurrentPosition')
external JSPromise<JSString> _jsGetCurrentPosition(
  JSBoolean highAccuracy,
  JSNumber timeoutMs,
);

/// Optional interface exposing exact browser geolocation failure reasons.
abstract interface class LocationErrorReporter {
  String? get lastErrorCode;
  String? get lastErrorMessage;
}

/// Real browser/mobile-browser geolocation adapter backed by
/// `navigator.geolocation.getCurrentPosition` (via `web/honkless_web_bridge.js`).
///
/// One-shot only (no continuous tracking), HTTPS-compatible, and never
/// fabricates a location if permission is denied or unavailable.
class WebLocationRepository
    implements LocationRepository, LocationErrorReporter {
  WebLocationRepository({this.highAccuracy = true, this.timeoutMs = 12000});

  final bool highAccuracy;
  final int timeoutMs;

  String? _lastErrorCode;
  String? _lastErrorMessage;

  @override
  String? get lastErrorCode => _lastErrorCode;

  @override
  String? get lastErrorMessage => _lastErrorMessage;

  @override
  Future<bool> isServiceEnabled() async {
    try {
      return _jsIsSecureContext().toDart && _jsHasGeolocation().toDart;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<LocationPoint?> getCurrentLocation() async {
    _lastErrorCode = null;
    _lastErrorMessage = null;
    try {
      final raw = (await _jsGetCurrentPosition(
        highAccuracy.toJS,
        timeoutMs.toJS,
      ).toDart)
          .toDart;
      final parsed = jsonDecode(raw) as Map<String, Object?>;
      if (parsed['ok'] == true) {
        final lat = (parsed['latitude'] as num?)?.toDouble();
        final lng = (parsed['longitude'] as num?)?.toDouble();
        final acc = (parsed['accuracy'] as num?)?.toDouble();
        final tsRaw = parsed['timestamp']?.toString();
        final ts = tsRaw != null ? DateTime.tryParse(tsRaw) : null;
        if (lat == null || lng == null) {
          _lastErrorCode = 'unavailable';
          _lastErrorMessage = 'Browser returned an invalid location reading.';
          return null;
        }
        return LocationPoint(
          latitude: lat,
          longitude: lng,
          accuracyMeters: (acc != null && acc >= 0 && acc.isFinite) ? acc : null,
          timestamp: (ts ?? DateTime.now()).toUtc(),
        );
      }
      _lastErrorCode = parsed['code']?.toString() ?? 'error';
      _lastErrorMessage = parsed['message']?.toString();
      return null;
    } catch (error) {
      _lastErrorCode = 'error';
      _lastErrorMessage = 'Could not read location: $error';
      return null;
    }
  }
}

LocationRepository createLocationRepository() => WebLocationRepository();
