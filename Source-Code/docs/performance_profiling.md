# HonkLess — Performance Profiling & Measured Results

## Status of measurements: NOT MEASURED

**No Android device profiling has been performed in this working environment.**
Flutter/Dart SDK, Android SDK 35 + platform-tools (`adb`), JDK 17 and a
connected Android device are not available here, so `flutter run --profile`,
`flutter test`, DevTools and `adb` measurements could not be executed. This
document deliberately contains **no invented frame rates, CPU percentages,
rebuild counts, tile-request counts or battery figures**. Every number below is
a configuration value in source code, not a device measurement.

## Changes made from code inspection (unmeasured on device)

| Area | Change | Source |
| --- | --- | --- |
| PCM sampling | Android capture rate set to `16000 Hz` before `AudioStreamer.audioStream` is opened (plugin default is `44100 Hz`), reducing PCM samples processed per second by ~64% for the RMS-only estimator while preserving an 8 kHz Nyquist band for traffic/horn energy. | `lib/core/constants/noise_thresholds.dart` (`pcmSampleRateHz`), `lib/features/monitoring/data/noise_meter_service_impl.dart` (`_defaultPcmStream`) |
| Estimate allocation / sampling | Every PCM buffer still updates EMA/jitter/buffer-count state, but `RelativeNoiseEstimate` objects and limitation sets are allocated only once per `NoiseThresholds.sampleInterval` (`1 s`) via `estimate(..., emitInterval:)`. Inline clamping avoids `num.clamp` boxing on each PCM sample. | `lib/features/monitoring/domain/services/relative_noise_estimator.dart`, `lib/features/monitoring/data/noise_meter_service_impl.dart` |
| Controller rebuilds | `_onTick()` no longer sends an unconditional 1 Hz `notifyListeners()` when a fresh 1 Hz reading already rebuilt listeners; a 750 ms coalescing window still updates the elapsed display during a stream stall. | `lib/features/monitoring/presentation/controllers/monitoring_controller.dart` |
| Widget rebuild scope | `_Controls` wrapped in `Selector` keyed to `(status, requestingMicrophone)`; `SettingsController` watched via `context.select` for only `locationDeclined` (Measure) or `preferences` + `onboardingCompleted` (root `MaterialApp`). `SampleTrendChart` and both `FlutterMap` instances wrapped in `RepaintBoundary`. | `lib/features/monitoring/presentation/screens/monitoring_screen.dart`, `lib/app.dart`, `lib/features/map_hotspots/presentation/screens/noise_map_screen.dart`, `lib/features/zones/presentation/screens/zones_screen.dart` |
| Derived-data work | `AggregatedInsightsScreen` caches its `AggregatedInsightsService.build(...)` projection per load so filter/sort changes do not recompute it; `LocalHotspotRepository` caches deserialized session rows until `invalidate()` is called on new/edited/deleted sessions or clear-data. | `lib/features/map_hotspots/presentation/screens/aggregated_insights_screen.dart`, `lib/features/map_hotspots/data/local_hotspot_repository.dart`, `lib/main.dart`, `lib/shared/widgets/app_shell.dart` |
| Map tiles & network | Shared `HonkLessTileLayer` uses `keepBuffer: 1`, `panBuffer: 0`, `TileDisplay.instantaneous()` and `EvictErrorTileStrategy.dispose`. The `TileLayer` instance is held stable across marker-selection rebuilds so `flutter_map` does not recreate its tile provider or re-request visible tiles for UI-only state changes. No remote data API is polled; the only network requests are user-triggered visible OSM tiles. | `lib/core/map/honkless_tile_layer.dart`, `lib/features/map_hotspots/presentation/screens/noise_map_screen.dart`, `lib/features/zones/presentation/screens/zones_screen.dart` |
| Resource release | Microphone subscription and estimator reset on stop/pause/navigation/backgrounding/disposal; generation-guarded `cancelLocationTagging()` discards late GPS fixes; `FlutterMap` and `TileLayer` unmount when switching to List view, changing destination, or showing loading/error/empty states. | `lib/features/monitoring/presentation/controllers/monitoring_controller.dart`, `lib/features/monitoring/data/noise_meter_service_impl.dart`, `lib/shared/widgets/app_shell.dart`, `lib/app.dart` |

## Reproducible measurement protocol (run on a modest Android device)

Device profile: low/mid-tier Android phone (e.g. 4 GB RAM, Android 11–13),
`com.honkless.app` built in **profile** mode (`flutter run --profile`), Wi-Fi
enabled, screen 60 Hz, battery >50%.

1. **Environment**: install Flutter stable + Android SDK 35 + platform-tools;
   `flutter pub get` in `Source-Code/`; connect device with `adb devices`.
2. **Baseline warm-up**: complete onboarding with *Continue without location*,
   open each destination once so SQLite and image caches are warm.
3. **Monitoring (5 min active session)**:
   - Start DevTools Performance/CPU profiler and timeline.
   - Tap **Start monitoring**, let it run 5 minutes with the screen on.
   - Count `notifyListeners` / widget rebuilds via DevTools (expected target:
     ~1 rebuild/s from the 1 Hz reading, not several per second).
   - Verify native PCM rate via `audio_streamer.actualSampleRate` (target
     `16000 Hz` on Android) and count emitted `RelativeNoiseEstimate` objects
     (target ~60 in 5 min).
   - Tap **Pause**, **Stop**, navigate away, and background the app; confirm
     the Android microphone privacy indicator turns off immediately and
     `MonitoringController.isMicrophoneActive == false`.
4. **Map & zones tile requests**:
   - Open Noise Map in Map view with network logging available (DevTools
     Network or an HTTP proxy); record the number of
     `tile.openstreetmap.org` requests on first open.
   - Tap 5 different area markers and record additional tile requests
     (target: 0 new tile requests for selection-only changes).
   - Switch to List view, then back; confirm map/tile widgets unmount and
     tile requests are served from cache.
   - Repeat on Zones screen.
5. **Frame & memory metrics**:
   - `adb shell dumpsys gfxinfo com.honkless.app framestats` during Map view
     panning and during an active monitoring session.
   - Record p95 frame time, janky frames %, and Java/native heap growth
     before/after 10 Map↔List switches.
6. **GPS / location**: with optional area tag enabled, complete one session and
   verify exactly one `geolocator.getCurrentLocation()` call with
   `LocationAccuracy.low` (logcat / DevTools), and 0 calls after Stop,
   navigation or backgrounding.

## Measured results table (fill only after running the protocol above)

| Scenario | Metric | Measured value | Device / OS / Flutter version |
| --- | --- | --- | --- |
| 5 min active monitoring | PCM capture rate (`actualSampleRate`) | NOT MEASURED | — |
| 5 min active monitoring | Estimates emitted / rebuilds per second | NOT MEASURED | — |
| 5 min active monitoring | p95 frame time / janky frames % | NOT MEASURED | — |
| Marker selection (5 taps) | Extra OSM tile HTTP requests | NOT MEASURED | — |
| Map↔List ×10 | Heap growth / p95 frame time | NOT MEASURED | — |
| Stop / background | Microphone & location active afterwards | NOT MEASURED | — |

Until these cells are filled with results from an actual device run, no
performance improvement claim is verified.
