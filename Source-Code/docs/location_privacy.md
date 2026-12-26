# Optional Location Tagging & Aggregation Privacy

## What is collected
- Nothing by default. `PrivacyConsent.aggregationOptIn` is `false`, and
  `Continue without location` sets `locationDeclined = true`.
- If the user explicitly taps **Enable location**, `PermissionService.requestLocation()`
  requests `permission_handler`'s `Permission.locationWhenInUse` at that point of
  use (never on startup, onboarding or status checks).
- With location granted and area tagging on, `LocationTaggingService` runs
  **one** `Geolocator.getCurrentPosition` lookup (low accuracy, 8-second timeout)
  *after* a completed session has produced at least one numeric sample.

## Precision reduction before storage or sharing
- `DefaultAreaCellMapper` + `GeoCellUtils.cellIdFor` quantize the ephemeral fix
  to a broad ~0.02° (~2.2 km) cell, stored as a two-decimal `lat_lng` ID.
- `LocationPoint` (the precise fix) lives only in memory during that lookup and
  is discarded immediately; it is never serialized, cached, logged or uploaded.
- `NoiseSession` stores only the optional `areaCellId` and rejects any value that
  is not a broad two-decimal cell ID.
- `NoiseHotspot` stores only the broad cell ID, its rounded center, aggregate
  relative dB and counts; its constructor rejects coordinates that do not match
  the cell center.

## Aggregation by area and time window
- `HotspotAggregator` buckets valid `userGenerated` sessions by `(areaCellId,
  coarse time bucket)`: 6-hour buckets for the 24-hour view, 1-day buckets for
  the 7-day view.
- A bucket is published only with >= 20 numeric samples from >= 3 distinct
  sessions (`RewardConstants.minSamplesForHotspot` /
  `minSessionsForHotspot`), so one long session cannot be published alone.
- `HotspotAggregator.buildShareableAggregates` requires `aggregationOptIn == true`
  and returns only aggregate `NoiseHotspot` objects — no session IDs, no
  raw audio, no individual session timestamps and no precise positions.
- `HotspotConfidence` reports sample and distinct-session coverage only (never
  acoustic accuracy). A single reading can never be presented as proof that a
  junction is noisy; the map screen always labels illustrative
  `DemoHotspotRepository` records as demo examples, separate from user data.
- `AggregatedInsightsService` and `AggregatedInsightsScreen` consume only those
  published `NoiseHotspot` aggregates, projecting them into `InsightBucket`
  values with broad area cell IDs and coarse time buckets only. No personal
  identifiers or exact user paths are present in the model or UI; see
  `docs/aggregated_insights.md`.

## Explicitly not collected or exposed
- No continuous location stream (`getPositionStream`) or background tracking.
- No background/"always" location permission.
- No continuous routes, polylines, cell sequences or per-sample coordinates.
- No exact home/work locations or inference about home/work.
- No individual travel histories or session-by-session location timeline.

## Denial, GPS failures and cancellation
- Denied, blocked, unavailable, GPS-off and no-fix outcomes produce exact
  actionable notices on `MonitoringScreen` and never fabricate a cell; see
  `docs/flow_error_handling.md`.
- A post-stop lookup can be cancelled with **Cancel area tag**, and is
  automatically cancelled on navigation, backgrounding, shell disposal, or
  turning area tagging off. Late fixes are discarded by generation guards.

## Revocation and deletion
- Turning off **Turn off area tag** sets `locationDeclined = true` and disables
  tagging for future sessions without affecting microphone measurement.
- OS revocation is detected by the permission status check on completion; the
  session is simply saved without a cell.
- **Delete local data** removes locally stored sessions (including optional
  area cells and personal labels), reward claims, `zone_bookmarks`, and consent
  preferences.
- In **Session history**, users can delete individual measurement summaries or
  all of them, edit/clear an optional short personal label, and remove an
  optional coarse area cell from a session. Deleting a session also deletes its
  local reward claim and its contribution to aggregated areas. Users can remove
  individual or all saved-place bookmarks; a bookmark stores only a `zoneId`,
  optional short personal label and UTC save time, never zone coordinates,
  rules or attribution.
