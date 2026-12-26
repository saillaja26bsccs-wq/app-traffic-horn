# Flow Failure Handling & Stop Guarantees

Every major flow produces an exact, actionable message when a permission,
sensor, GPS, local-data, network or map-service operation fails. Failures never
silently substitute demo content, another time window, unrelated zones or
falsely current data, and never claim a check passed unless it actually ran.

## Shared messaging (`core/utils/error_messaging.dart`)
- `ErrorMessaging.dataLoad(context, error)` includes the exact error string and
  distinguishes `FormatException` (damaged stored data → suggest **Delete local
  data** in Settings), network failures (`SocketException`, `HttpException`,
  `HandshakeException` → check connection, cached summaries only for the exact
  matching snapshot), and other storage errors (check device storage).
- `ErrorMessaging.localWrite(context, error)` reports exact save/edit/delete
  failures and explicitly states that nothing unverified was saved.
- `ErrorMessaging.mapTiles(error)` preserves the exact tile error and points to
  retrying map tiles or using the list view; local/cached overlays remain
  labelled with their last-updated UTC time.

## Point-of-use microphone failures
- **Denied / blocked / unavailable** (`AppStrings.microphoneDenied`,
  `microphoneBlocked`, `microphoneUnavailable`) are shown on `MonitoringScreen`
  with a **Open device settings** action when blocked. No audio is captured.
- **Start failure** (`AppStrings.microphoneStartFailed` plus exact error) is
  shown if the plugin throws; the monitor returns to idle and releases the
  native stream.
- **Stream error / stall / permission revoked on resume**:
  `MonitoringController` stops once via the session generation guard, saves one
  numeric summary (if samples exist), sets `interruptionNotice` with the exact
  reason/error, and releases the microphone. `NoiseMeterServiceImpl` cancels
  the plugin subscription and forwards the exact stream error so the session
  ends immediately instead of waiting for the 10-second stall watchdog.
- **Save failure** (`AppStrings.sessionSaveFailed` plus exact error) leaves the
  microphone off, clears `lastSession`, and suggests checking device storage.

## Optional location / GPS failures
- Status checks never prompt. Only **Enable location** calls
  `PermissionService.requestLocation()`; **Turn off area tag** opts out.
- `LocationTaggingOutcome` maps to actionable notices with
  `AppStrings.locationDenied`, `locationBlocked`, `locationUnavailable`,
  `locationServicesOff` and `locationNoFix`, always adding
  `locationTaggingSkipped` and confirming no location processing remains
  active. No precise coordinates are ever saved or fabricated.
- `MonitoringScreen` shows an **Adding optional broad area tag** notice with a
  **Cancel area tag** button while a post-stop lookup is in flight, and a
  **Dismiss** action on the outcome notice.

## No silent microphone or location continuation after Stop
- `MonitoringController` single-flight guards (`_sessionGeneration`,
  `_finalizedGeneration`, `_locationTaggingGeneration`,
  `_meterStopInFlight`) guarantee at most one session finalization and
  serialized native microphone release.
- `isMicrophoneActive` is true only while the plugin stream is subscribed;
  `hasActiveTasks` also covers timers, in-flight operations and post-stop area
  lookups.
- `stop()` releases the stream, timer and watchdog **before** optional
  tagging or persistence. `cancelLocationTagging()` increments the generation
  and discards any late fix; it is called by `AppShell` on navigation/back and
  disposal, `HonkLessApp` on backgrounding/detaching, `MonitoringScreen` on
  disposal, `SettingsScreen` before clearing local data, and
  `setLocationTaggingEnabled(false)`.
- Coarse-area lookup happens only for `SessionEndReason.userStopped` after a
  completed session with samples; navigation, backgrounding, stream errors and
  stalls never start a location lookup.

## Malformed data, network and map-service fallbacks
- `SeedAssetLoader` and `SeedZoneRepository` throw `FormatException` with the
  exact bundled path/row on missing or invalid seed JSON; `ZonesScreen` shows
  the error and falls back only to a cached zone guide labelled with its
  last-updated UTC time (or an explicit unavailable state).
- `SqfliteLocalDatabase.getAll` wraps invalid payloads/JSON in
  `FormatException` naming the collection and record ID; **Delete local data**
  remains usable to clear damaged records.
- `NoiseMapScreen`, `AggregatedInsightsScreen`, `ZonesScreen`,
  `SessionHistoryScreen`, `RewardsController` and `HomeScreen` catch load and
  write errors, show exact messages with retry actions, and render safe
  fallback/empty states. Cached summaries are keyed by exact
  `(source, scope, time window)` and always labelled
  `Cached · last updated YYYY-MM-DD HH:mm UTC`.
- `TileLayer.errorTileCallback` on both map views reports the exact tile error
  via `TileUnavailableNotice`, offering **Retry map tiles** and **Use list
  view**; no substitute basemap or falsely current background is shown.
