# HonkLess — Project Structure & Dependencies

Feature-first, layered Flutter architecture. Every feature owns its `data/`, `domain/` and `presentation/` layers; cross-cutting infrastructure lives in `core/`; shared UI lives in `shared/`.

## Folder contract

```text
Source-Code/
├── pubspec.yaml                       # minimal, documented dependency set
├── analysis_options.yaml              # include: package:flutter_lints/flutter.yaml
├── assets/
│   ├── data/seed_data.json            # offline seed dataset (valid JSON)
│   └── images/.gitkeep                # registered in pubspec, ready for bundled images
├── docs/
│   ├── architecture.md                # module boundaries and data flow
│   ├── design_system.md               # Material 3 palette, typography, accessibility
│   ├── flow_error_handling.md         # exact error messages, fallbacks & stop guarantees
│   ├── performance_profiling.md       # profiling protocol + measured device results
│   ├── history_and_saved_places.md    # minimal user-controlled history & bookmarks
│   ├── settings_and_data.md           # theme/accessibility, notifications, on-device vs backend
│   └── project_structure.md           # this file
├── lib/
│   ├── main.dart                      # bootstrap + AppDependencies + MultiProvider
│   ├── app.dart                       # MaterialApp, themes, onboarding / AppShell gate
│   ├── core/
│   │   ├── constants/                 # colors, spacing, icons, strings, thresholds
│   │   ├── models/                    # RecordModel, RecordOrigin, RecordTimestamp,
│   │   │                              # ModelValidation (strict typed primitives)
│   │   ├── permissions/               # PermissionService (mic/location boundary)
│   │   ├── routing/                   # AppDestination enum + primaryDestinations
│   │   ├── services/
│   │   │   ├── app_dependencies.dart  # explicit composition root
│   │   │   ├── local_storage.dart     # LocalDatabase interface
│   │   │   ├── in_memory_local_storage.dart
│   │   │   ├── sqflite_local_storage.dart
│   │   │   ├── local_storage_factory.dart    # conditional import (native vs web)
│   │   │   ├── platform_support.dart  # kIsWeb capability checks
│   │   │   ├── offline_cache.dart     # LocalOfflineCache + CachedSnapshot (UTC)
│   │   │   └── seed_asset_loader.dart # reads assets/data/seed_data.json
│   │   ├── map/                       # HonkLessTileLayer (low-memory OSM tiles)
│   │   ├── theme/                     # Material 3 ThemeData, typography scale,
│   │                              # HonkLessColors semantic ThemeExtension
│   │   └── utils/                     # error_messaging, utc_time_format,
│   │                                  # dB math, coarse geo cell
│   ├── features/
│   │   ├── home/                      # Home screen: explanation, navigation,
│   │   │   │                          # read-only permission status, latest session
│   │   │   └── presentation/screens/
│   │   ├── onboarding/                # First-use privacy & permission explanation
│   │   │   └── presentation/screens/  # OnboardingScreen (no OS prompts)

│   │   ├── monitoring/                # microphone processing + relative noise estimation
│   │   │   └── presentation/screens/  # MonitoringScreen, SessionHistoryScreen
│   │   │   ├── data/                  # audio_streamer adapter, web stub, factory,
│   │   │   │                          # LocalNoiseSessionRepository (user edits/deletes),
│   │   │   │                          # horn heuristic
│   │   │   ├── domain/                # NoiseReading, NoiseBand, HornEvent,
│   │   │   │                          # NoiseSession, RelativeNoiseEstimate,
│   │   │   │                          # RelativeNoiseEstimator, contracts
│   │   │   └── presentation/          # MonitoringController, MonitoringScreen
│   │   ├── location/                  # GPS + coarse area-cell mapping
│   │   │   ├── data/                  # geolocator adapter, web stub, factory,
│   │   │   │                          # DefaultAreaCellMapper
│   │   │   ├── domain/                # LocationPoint, AreaCell, contracts
│   │   │   └── presentation/          # (future: location status UI)
│   │   ├── map_hotspots/              # aggregated noisy junction areas & insights
│   │   │   ├── data/                  # LocalHotspotRepository, MapSummaryCache,
│   │   │   │                          # DemoHotspotRepository,
│   │   │   │                          # DemoInsightsRepository (illustrative only)
│   │   │   ├── domain/                # NoiseHotspot, TimeWindow,
│   │   │   │                          # HotspotConfidence, HotspotAggregator,
│   │   │   │                          # AggregatedInsightsService,
│   │   │   │                          # AggregatedInsight, InsightBucket,
│   │   │   │                          # AreaInsight, InsightTrend, InsightSort
│   │   │   └── presentation/          # NoiseMapScreen (flutter_map + list),
│   │   │                              # AggregatedInsightsScreen
│   │   ├── zones/                     # designated no-honking zones
│   │   │   ├── data/                  # SeedZoneRepository, ZoneGuideCache,
│   │   │   │                          # DemoZoneContent,
│   │   │   │                          # LocalSavedZoneRepository
│   │   │   ├── domain/                # NoHonkingZone, ZoneCategory, ZoneStatus,
│   │   │   │                          # SavedZoneBookmark, SavedZoneRepository
│   │   │   └── presentation/          # ZonesScreen (flutter_map + list + bookmarks)
│   │   ├── rewards/                   # deterministic, transparent reward rules
│   │   │   ├── data/                  # LocalRewardRepository (idempotent ledger),
│   │   │   │                          # DemoRewardContent (labelled opt-in preview)
│   │   │   ├── domain/                # RewardEngine, RewardCalculationService,
│   │   │   │                          # RewardClaimService, RewardConstants,
│   │   │   │                          # RewardBadge/RewardProgress,
│   │   │   │                          # RewardProviderStatus, models
│   │   │   └── presentation/          # RewardsController, RewardsScreen
│   │   └── settings_privacy/          # consent, preferences, permissions, local deletion
│   │       ├── data/                  # SharedPrefsConsentRepository,
│   │       │                          # SharedPrefsPreferencesRepository,
│   │       │                          # LocalDataServiceImpl, in-memory test doubles
│   │       ├── domain/                # PrivacyConsent, AppPreferences,
│   │       │                          # Consent/PreferencesRepository, LocalDataService
│   │       └── presentation/          # SettingsController, SettingsScreen
│   └── shared/
│       ├── demo/                      # clearly labelled illustrative demo data
│       └── widgets/                   # app_shell, responsive_navigation,
│                                      # metric_card, warning_banner, empty_state,
│                                      # loading_state, section_header, status_chip,
│                                      # noise_band_badge, session_summary_card,
│                                      # sample_trend_chart, cached_data_notice
└── test/                              # mirrors lib/ (unit, widget, data tests)
```

## Separation of responsibilities

| Concern | Owned by | Must NOT do |
|---|---|---|
| Screens & navigation | `features/*/presentation/screens/`, `shared/widgets/app_shell.dart`, `shared/widgets/responsive_navigation.dart` | Direct plugin calls, raw dB/aggregation math |
| Reusable widgets | `shared/widgets/` | Depend on a specific feature's repository or plugin |
| Data models | `features/*/domain/models/` | Import Flutter widgets or plugin SDKs |
| Repositories | `features/*/data/` | Build UI or hold `BuildContext`; depend on `LocalDatabase` / `SeedAssetLoader` interfaces |
| App services | `core/services/` | Know feature-specific business rules |
| Permissions | `core/permissions/permission_service.dart` | Be called from widgets directly (go through controllers) |
| Local storage | `core/services/local_storage.dart` + implementations | Leak `sqflite` types into feature code |
| Assets | `assets/data/`, `assets/images/`, `core/services/seed_asset_loader.dart` | Be read via hard-coded paths outside the loader |

### Explicit module boundaries

- **Microphone processing vs. noise estimation:** `monitoring/data/noise_meter_service_impl.dart` is the only platform adapter for microphone input. It requests `PermissionService.requestMicrophone()` only inside `start()` (point of use), subscribes to `audio_streamer`'s short-lived normalized PCM buffers, and feeds every buffer to the pure `RelativeNoiseEstimator` (`monitoring/domain/services/`) for RMS→relative-level conversion, 2-second EMA smoothing, and confidence/limitation reporting. Only 1 Hz numeric `RelativeNoiseEstimate` values leave the adapter; `core/utils/db_calculator.dart` and `monitoring/domain/models/noise_reading.dart` hold pure amplitude→relative-level and band classification helpers, and `docs/noise_estimation_method.md` documents the method and its uncalibrated status. Raw audio is never buffered, stored, uploaded or transcribed; `stop()` cancels the plugin subscription to release the microphone on Stop, Pause, navigation or app backgrounding (`HonkLessApp` lifecycle observer).
- **Session lifecycle & interruptions:** `monitoring/presentation/controllers/monitoring_controller.dart` is the sole owner of `idle → running ⇄ paused → idle`, real UTC start/end timestamps, active duration (excluding pauses), pause count, interruption reason and single-session finalization. Overlapping start/pause/resume/stop calls share one in-flight operation and a session generation guard, so repeated stops or simultaneous interruption sources save at most one `NoiseSession`. Navigation (`AppShell`), backgrounding (`HonkLessApp`), stream errors, stream stalls (`NoiseThresholds.streamStallTimeout`) and revoked permission on Resume all call `stop(reason: ...)`, which releases the plugin before completing; `isMicrophoneActive` is false after any session end. `MonitoringScreen` shows mic active/inactive state, interruption notices, and the last saved session summary. Optional coarse-area tagging is disabled by default and, once enabled, runs only at completion before saving the session summary.
- **Location handling:** `location/data/geolocator_location_repository.dart` exposes only one-shot low-accuracy `getCurrentLocation()` (no position stream). `location/domain/services/location_tagging_service.dart` performs a single permission-checked lookup **after** a completed session; `DefaultAreaCellMapper` + `core/utils/geo_cell_utils.dart` reduce it immediately to a broad ~0.02° (~2.2 km) two-decimal area cell. Precise coordinates, routes, home/work locations and travel histories are never persisted or shared. See `docs/location_privacy.md`.
- **Map data:** `map_hotspots/domain/services/hotspot_aggregator.dart` is pure Dart and UI-independent; it aggregates valid user sessions by broad area cell and coarse 6-hour/1-day time buckets with >= 20 samples from >= 3 distinct sessions, and `buildShareableAggregates` requires `aggregationOptIn`. `LocalHotspotRepository` feeds it from local sessions; `DemoHotspotRepository` supplies clearly marked illustrative examples only. `NoiseMapScreen` renders `NoiseHotspot` objects with `flutter_map` broad-area circles/markers and a list view, showing sample count, distinct session count, time period, and `HotspotConfidence` coverage for each area, plus loading/error/no-data states. No single reading is ever presented as proof that a junction is noisy. `AggregatedInsightsService` (`domain/services/aggregated_insights_service.dart`) projects only those published aggregates into `InsightBucket`/`AreaInsight` trend models with broad ~2.2 km area cell IDs and coarse 6-hour/1-day buckets — structurally excluding personal identifiers and exact paths. `AggregatedInsightsScreen` provides period/coverage/band/area/sort filters, sample counts, distinct-session counts, coverage labels, loading/exact-error/empty states, opt-in illustrative `DemoInsightsRepository` preview, and a prominent notice that prototype insights are **not an official city noise survey**; see `docs/aggregated_insights.md`.
- **No-honking zones:** `zones/domain/models/no_honking_zone.dart` carries `ZoneCategory` (`hospital`, `school`, `other`), status, attribution (`source`, `verifier`, `verifiedAt`), `updatedAt`, and origin. Only non-illustrative `userGenerated` records with named source, verifier and verification timestamp can be `ZoneStatus.verified`; seed rows are normalized by `ZoneDemoContent.demonstrationFrom` into `RecordOrigin.sample`/`pending` demonstrations with an explicit disclaimer, stripped of any invented rules, hours or verification. `ZonesScreen` provides a `flutter_map` + list interface with category filters, source and last-updated information on every entry, loading/error/no-data states, prominent demonstration labelling, and optional bookmarks. `SavedZoneBookmark` (`LocalSavedZoneRepository`) stores only `zoneId`, an optional short personal label and UTC `savedAt`; coordinates, rules and attribution are always resolved from `ZoneRepository`.
- **User-controlled history:** `monitoring/presentation/screens/session_history_screen.dart` presents **Measurement summaries** and **Saved places** tabs. `UserDataSessionRepository`/`UserDataRewardRepository` support editing only a short personal `NoiseSession.label` or removing the coarse `areaCellId`, and deleting individual/all sessions together with their reward claims. Derived numeric estimates, UTC timestamps, validity and provenance stay immutable, and `SavedZoneRepository` supports editing/clearing a bookmark's personal label and deleting individual/all bookmarks. No raw audio is ever persisted; see `docs/history_and_saved_places.md`.
- **Reward rules:** `rewards/domain/services/reward_engine.dart`, `reward_calculation_service.dart` and `reward_claim_service.dart` with `RewardConstants` are pure, versioned (`v1`), deterministic logic with no UI or platform-plugin imports; `docs/reward_rules.md` publishes eligibility, uncertainty, exclusions and duplicate/invalid claim prevention. `RewardCalculation` explains every rule, numeric input, exclusion and uncertainty note; `RewardClaimService` derives the deterministic `reward:<policy>:<sessionId>` key and `LocalRewardRepository` persists at most one `RewardTransaction` per session. `RewardBadge`/`RewardProgress` derive transparent badges and tier progress from real points; `RewardProviderStatus` keeps the prototype non-monetary unless an approved provider is integrated; `DemoRewardContent` supplies opt-in, clearly labelled demo awards that never enter real totals. Horn-like spikes are ambient environment signals only — no driver is detected, blamed or punished.
- **Failure handling & stop guarantees:** `core/utils/error_messaging.dart` supplies exact, actionable messages for malformed local/seed data, storage errors, network failures and map-tile errors; `shared/widgets/cached_data_notice.dart` labels cached fallbacks with their UTC last-updated time and `TileUnavailableNotice` offers tile retry or list view without substituting falsely current content. `MonitoringController` uses session/location-tagging generations and single-flight guards to release the microphone before finalization and cancel/discard any post-stop coarse-area read on navigation, backgrounding, opt-out, data clearing or disposal. See `docs/flow_error_handling.md`.
- **Privacy controls & feature-time permissions:** `settings_privacy/` owns consent persistence (`SharedPrefsConsentRepository`), local appearance/accessibility preferences (`SharedPrefsPreferencesRepository`, `AppPreferences`), local deletion (`LocalDataServiceImpl`), read-only permission status checks (`PermissionService.snapshot()`), disabled prototype notification controls, explicit on-device vs backend data explanations, and privacy notices (`core/constants/app_strings.dart`). See `docs/settings_and_data.md`. Aggregation opt-in defaults to `false`. First-use `OnboardingScreen` explains microphone/location use, processed data and non-collected data without calling any `request()` API; `Get started` and `Continue without location` persist `onboardingCompleted`. Microphone is requested only when tapping `Start monitoring`, and optional location only when tapping `Enable location` in `MonitoringScreen` (`Turn off area tag` opts out); Home shows read-only status. Denied/blocked/unavailable states show explicit guidance and an "Open device settings" action for blocked permissions.

## Dependencies — why each is needed

Only dependencies used by the architecture are kept; unused `cupertino_icons` and `intl` were removed (Material icons come from `flutter/material.dart`, and date formatting can use `DateTime.toIso8601String()` until localized formatting is actually required).

| Dependency | Kind | Why needed |
|---|---|---|
| `flutter` (sdk) | runtime | Framework, Material 3 widgets, rendering, asset bundle |
| `provider` ^6.1.2 | runtime | Lightweight `ChangeNotifier` state for the three feature controllers |
| `permission_handler` ^11.3.1 | runtime | Unified microphone/location permission status and requests (`PermissionService`) |
| `audio_streamer` ^4.3.0 | runtime | Short-lived normalized PCM buffers from the microphone (`monitoring/data`), reduced on-device to numeric relative levels by `RelativeNoiseEstimator`; raw PCM is never stored (`RECORD_AUDIO` must be declared in `AndroidManifest.xml`) |
| `geolocator` ^13.0.2 | runtime | GPS position and location-service checks (`location/data`) |
| `flutter_map` ^7.0.2 | runtime | OpenStreetMap rendering for hotspots/zones without proprietary map SDK keys |
| `latlong2` ^0.9.1 | runtime | Coordinate primitives used by `flutter_map` and area-cell centers |
| `sqflite` ^2.4.1 | runtime | Offline-first local persistence for sessions and reward history |
| `path` ^1.9.0 | runtime | Resolves the platform-specific SQLite database path |
| `shared_preferences` ^2.3.3 | runtime | Key-value persistence for privacy consent and aggregation opt-in |
| `uuid` ^4.5.1 | runtime | Stable unique IDs for sessions and reward transactions (used in M2/M5) |
| `flutter_test` (sdk) | dev | Unit and widget tests |
| `flutter_lints` ^5.0.0 | dev | Recommended lint set referenced by `analysis_options.yaml` |

## Local storage contract

`LocalDatabase` exposes `initialize`, `put(collection, id, values)`, `getAll(collection)`, `delete`, `clear`. On Android/iOS, `SqfliteLocalDatabase` stores one JSON document per `(collection, id)` in a single `records` table (`honkless.db`, version 1); on web and in tests, `InMemoryLocalDatabase` provides the same API. Conditional imports in `local_storage_factory.dart`, `noise_meter_factory.dart`, and `location_repository_factory.dart` select native or web implementations at compile time.

| Collection / key | Owner | Contents |
|---|---|---|
| `noise_sessions` | `LocalNoiseSessionRepository` | ID, real UTC `startedAt`/`endedAt`, average/peak relative dB, horn count, sample count, `activeDuration` (excluding pauses), `pauseCount`, `endReason`, optional broad ~2.2 km `areaCellId`, validity, `origin`, optional short personal `label` |
| `reward_transactions` | `LocalRewardRepository` | ID (= `claimKey`), session ID, UTC createdAt, v1 `RewardBreakdown`, numeric `inputs`, `claimKey`, `origin` |
| `zone_bookmarks` | `LocalSavedZoneRepository` | `zoneId`, optional short personal `label`, UTC `savedAt` (no coordinates, rules, source or status) |
| `honkless.consent.*` | `SharedPrefsConsentRepository` | `onboardingCompleted`, `microphoneExplained`, `locationExplained`, `locationDeclined`, `aggregationOptIn` (default `false`) |
| `honkless.prefs.*` | `SharedPrefsPreferencesRepository` | `themeMode` (`system`/`light`/`dark`), `textSize` (`standard`/`large`/`extraLarge`), `reduceMotion`, `highContrast` (all local display settings, preserved by clear-data) |
| `offline_cache` | `LocalOfflineCache` (`MapSummaryCache`, `ZoneGuideCache`) | Exact `(scope, time window)` real/demo map+insights summaries and last loaded zone guide, each with its UTC `cachedAt`; never replayed for a different window or source |

### Typed models & provenance

Every record model in `features/*/domain/models/` implements `RecordModel` with strict factories (`fromMap`) and `toMap()` serialization validated by `core/models/model_validation.dart` (UTC-normalized `RecordTimestamp`, finite dB/lat/lng/count bounds, enum and timestamp checks; invalid data throws `FormatException`). `RecordOrigin` separates `userGenerated` records from `demo` and `sample` illustrative content:
- Local session and reward repositories reject illustrative writes and filter out legacy illustrative rows on read.
- `HotspotAggregator` and `RewardEngine` ignore non-`userGenerated` sessions.
- `SeedZoneRepository` normalizes seed JSON zones through `ZoneDemoContent` as `sample`/`pending` demonstrations (no invented restrictions) and user suggestions as `userGenerated`/`pending` with a non-authoritative source.
- `SessionSummaryCard`, `NoiseMapScreen`, `AggregatedInsightsScreen`, and `ZonesScreen` display explicit `Demo`/`Sample` chips and notices whenever illustrative records are shown.

## Platform guards & preview behavior

`PlatformSupport.isWeb` / `kIsWeb` and conditional imports keep Chrome preview runnable:
- Web: `WebNoiseMeterService` emits no fabricated readings; `WebLocationRepository` returns `false`/`null`; `InMemoryLocalDatabase` replaces SQLite; `PermissionService` reports `unknown` (shown as "Unavailable in browser preview") without requesting permissions.
- Native: `NoiseMeterServiceImpl` uses the real `audio_streamer` PCM stream (AndroidManifest must declare `android.permission.RECORD_AUDIO`); horn heuristic (MIC-3), geolocator wiring (LOC-1..LOC-3) and real-device relative-level validation remain to be tuned on hardware. No acoustic calibration has been performed; see `docs/noise_estimation_method.md`.

## Testing strategy

Tests mirror `lib/`: pure helpers (`core/utils`, `HotspotAggregator`, `DbCalculator`, `RelativeNoiseEstimator`, `RewardEngine`), microphone privacy/lifecycle behavior with injected PCM streams, data round-trips against `InMemoryLocalDatabase`, and widget tests wrapping `HonkLessApp` in `MultiProvider` (see `test/widget_test.dart`). **Validation requires the Flutter SDK** (`flutter pub get`, `flutter analyze`, `flutter test`); the SDK is not installed on the current machine, so these commands have not been run yet.
