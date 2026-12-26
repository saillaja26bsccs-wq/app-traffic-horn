# Settings, Accessibility & Data Boundaries

`SettingsScreen` is organized into five sections: **Theme & accessibility**,
**Notifications**, **Permission status**, **Data management**, and a privacy
notice sheet. All preferences are local only; there are no accounts, tracking
SDKs, advertising IDs, or cloud uploads.

## Theme & accessibility
- Persisted via `AppPreferences` / `PreferencesRepository`
  (`SharedPrefsPreferencesRepository`, prefix `honkless.prefs.`), loaded by
  `SettingsController` and applied in `HonkLessApp`:
  - **Theme mode**: System (default), Light, Dark → `ThemeMode`.
  - **Text size**: Standard `1.0` (default), Large `1.15`, Extra large `1.3` →
    `MediaQuery.textScaler`.
  - **Reduce motion**: default off → `MediaQuery.disableAnimations`.
  - **High contrast**: default off → `AppTheme.light/highContrast` /
    `AppTheme.dark/highContrast` strengthen structural borders and body text
    weight while preserving WCAG AA ≥ 4.5:1 semantic color pairs.
- All controls meet ≥ 48 dp touch targets in light and dark themes.

## Notifications
- `Noise alerts & reminders` is explicitly **off and disabled**. The prototype
  has no notification service, does not request OS notification permission,
  and runs no background alerts, reminders, or engagement tracking. No plugin
  or fake toggle is added.

## Permission status
- Read-only `StatusChip` rows show current microphone and `PermissionService.snapshot()`.
- Status checks never trigger a prompt. `Check status` calls `snapshot()` again;
  `Device settings` (shown only when blocked on native) calls
  `PermissionService.openSettings()`.
- OS prompts occur only at point of use: `Start monitoring` (microphone) and
  `Enable location` (optional coarse area tag). See `docs/location_privacy.md`.

## Data management: on-device vs backend
### What remains on this device
- `noise_sessions`: numeric `dB rel.` average/peak, horn count, sample count,
  UTC timestamps, active duration, validity, optional ≤ 60-character personal
  label, optional broad ~2.2 km `areaCellId`.
- `reward_transactions`: local non-monetary claim key, numeric rule inputs and
  point breakdown.
- `zone_bookmarks`: zone ID, optional short personal label, UTC save time.
- Locally computed aggregate hotspot/insight caches and bundled
  `assets/data/seed_data.json` demonstration zones.
- Privacy consent, onboarding completion, and theme/accessibility preferences.

### What may be shared with a backend
- **Today: nothing.** No backend account, cloud upload, analytics or tracking
  SDK, crash-report data upload, or notification service exists.
- Only if the user turns on `Share anonymized metrics for hotspots` **and** a
  future backend is explicitly integrated: aggregate counts and average
  `dB rel.` for a broad ~2.2 km area cell and coarse 6-hour/1-day time bucket,
  published only with ≥ 20 samples from ≥ 3 distinct sessions.
- Never shared: raw audio, transcripts, precise GPS coordinates, continuous
  routes, home/work locations, individual travel histories, session IDs,
  personal labels, reward claims, bookmarks, or device identifiers.
- In this prototype, `aggregationOptIn` only permits local preparation of
  shareable aggregates (`HotspotAggregator.buildShareableAggregates`); no
  network transmission occurs.

## Clear local data
- `Clear local data` opens a confirmation dialog that enumerates exactly what
  is deleted (sessions, labels, area cells, reward claims, bookmarks, aggregate
  caches, privacy consent including aggregation opt-in) and what remains (the
  installed app, bundled demonstration zone examples, OS permission grants,
  the onboarding-completed flag, and theme/accessibility preferences).
- `SettingsController.deleteLocalData()` → `LocalDataServiceImpl` clears
  `LocalDatabase` (all collections, including `zone_bookmarks`) and resets
  privacy consent flags while preserving `onboardingCompleted`. Theme and
  accessibility preferences are preserved so display settings survive.
  `AppShell` reloads `RewardsController` and cached derived views afterward.
- No account or server copy exists to delete.
- `SettingsScreen` cancels any in-flight coarse-area lookup before clearing
  data, and reports exact errors via `ErrorMessaging.localWrite`.

## Failure handling across flows
Exact permission, GPS, interrupted-session, malformed-data, network and
map-tile messages, plus safe fallback screens and stop guarantees, are
documented in `docs/flow_error_handling.md`.
