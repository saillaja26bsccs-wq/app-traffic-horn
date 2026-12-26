# HonkLess - Source Code

HonkLess is a Flutter mobile app that estimates surrounding traffic/horn noise, shows aggregated noisy hotspots, displays verified no-honking-zone information, and encourages quieter driving through transparent rewards.

## Architecture

The project uses a feature-first, layered structure:

```text
lib/
  main.dart
  app.dart
  core/                     # cross-cutting app infrastructure
    constants/              # thresholds, reward rules config, map/privacy strings
    permissions/            # runtime permission abstraction
    routing/                # app routes / shell navigation
    services/               # local DB, app bootstrap, clock/id helpers
    theme/                  # Material 3 light/dark themes
    utils/                  # pure helpers (dB/band mapping, geo cell, formatters)
  features/
    monitoring/             # microphone capture, noise readings, horn events, sessions
      data/                 # mic/noise-meter adapters, local session DAO/repository impl
      domain/               # entities, repository interfaces, noise/horn services
      presentation/         # controller + screens/widgets
    location/               # permissioned location & privacy-preserving area cell mapping
      data/                 # geolocator adapter, repository impl
      domain/               # LocationPoint/AreaCell models, repository/service interfaces
    map_hotspots/           # aggregated noisy-junction areas (local-first, sync-ready)
      data/                 # local DAO/seed asset loader, repository impl
      domain/               # hotspot model, aggregation service, repository interface
      presentation/         # map/list UI
    zones/                  # no-honking zones (verified/pending), suggestions
      data/                 # local/seed repository impl
      domain/               # zone model/status, proximity/repository interfaces
      presentation/         # map/list/detail/suggest UI
    rewards/                # transparent rule engine, claim service and history
      data/                 # local reward repository (idempotent claim ledger)
      domain/               # rule policy, engine, calculation/claim services, models
      presentation/         # rewards/rules/exclusions/breakdown UI
    settings_privacy/       # consent, permissions status, data deletion, privacy copy
      data/                 # consent/local-data repositories
      domain/               # consent/data-control interfaces/models
      presentation/         # settings/privacy screens
  shared/                   # reusable widgets/models used by multiple features
assets/
  data/                     # seeded zones/hotspots for offline-first MVP
  images/                   # app images/icons (placeholder)
docs/                       # architecture/privacy/test notes
test/                       # unit/widget tests mirroring lib/
```

### Separation of responsibilities

- **Microphone processing**: `features/monitoring/data/noise_meter_service_impl.dart`, `web_noise_meter_service.dart`, `noise_meter_factory.dart` (platform/plugin adapters only).
- **Noise estimation / horn detection**: `features/monitoring/domain/services/relative_noise_estimator.dart` and `monitoring_services.dart` (pure/testable Dart logic; no UI). Method, smoothing, confidence and uncalibrated limitations are documented in `docs/noise_estimation_method.md`.
- **Location handling**: `features/location/*` (permissioned position + coarse area-cell mapping).
- **Map data / hotspot aggregation**: `features/map_hotspots/*` (aggregation rules separated from map rendering).
- **Reward rules**: `features/rewards/domain/services/*` (versioned v1, transparent, deterministic; no UI/storage). Full rules, eligibility, uncertainty, exclusions and duplicate/invalid claim prevention are published in `docs/reward_rules.md`; horn-like spikes never identify or punish an individual driver.
- **Privacy controls**: `features/settings_privacy/*` + privacy constants; raw audio is never stored/uploaded, aggregation is opt-in.

## Dependency rationale (minimal)

See [`docs/project_structure.md`](docs/project_structure.md) for the full folder contract, platform boundaries, local storage schema and dependency rationale.

| Dependency | Why needed |
|---|---|
| `provider` | Simple, lightweight state management for controllers (`ChangeNotifier`) without heavy boilerplate. |
| `permission_handler` | Unified runtime permission requests/status for microphone and location (Android-first). |
| `audio_streamer` | Short-lived normalized PCM buffers for on-device relative noise estimation (raw audio discarded immediately, never stored). |
| `geolocator` | Location permission/service checks and current position for junction/zone context. |
| `flutter_map` + `latlong2` | OpenStreetMap-based map rendering for hotspots/zones without proprietary map SDK keys. |
| `sqflite` + `path` | Offline-first local persistence for sessions, rewards, and cached/seeded map/zone records. |
| `shared_preferences` | Small key-value storage for consent/settings flags (aggregation opt-in, privacy acknowledgements). |
| `uuid` | Stable unique IDs for sessions/events/transactions. |
| `flutter_test` / `flutter_lints` (dev) | Built-in testing and linting; no extra runtime cost. |

## External services / real-device notes

- **Real-device required:** microphone capture, relative-level/horn behavior, location permission/GPS, performance/background interruptions, and performance profiling. No acoustic calibration or device performance measurement has been performed in this environment; see `docs/noise_estimation_method.md` and `docs/performance_profiling.md` (which documents the profiling protocol and leaves measured results explicitly unrecorded until a modest Android device is available).
- **External service (network):** map tiles (OpenStreetMap) when viewing online maps.
- **Future/prod external service (not required for MVP architecture):** backend for cross-user hotspot aggregation and verified zone admin feed. Repositories/interfaces are designed so a remote data source can be added without changing UI/domain logic.

## Run (after Flutter SDK is installed)

```powershell
cd Source-Code
flutter pub get
flutter run -d chrome --web-port=8080
flutter test
flutter analyze
```
