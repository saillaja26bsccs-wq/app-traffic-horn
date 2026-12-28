# HonkLess (`app-traffic-horn`)

HonkLess is a Flutter app that estimates surrounding traffic and horn noise, displays aggregated noisy hotspots and designated no-honking zones, and encourages quieter driving through transparent, non-monetary rewards.

## Live Web Preview

- **GitHub Pages:** https://saillaja26bsccs-wq.github.io/app-traffic-horn/

> **Note:** On HTTPS mobile and desktop browsers (such as Chrome on Android), microphone capture uses `navigator.mediaDevices.getUserMedia` + Web Audio API and location uses `navigator.geolocation`. Grant permissions when prompted inside **Measure noise** or **Noise Map → Show my location**.

## Google Maps API Key Configuration

- **Web / GitHub Pages (recommended):** Add a repository secret named `GOOGLE_MAPS_API_KEY` under **Settings → Secrets and variables → Actions**. The deploy workflow passes it via `--dart-define=GOOGLE_MAPS_API_KEY=...`.
- **Web local build:**
  ```powershell
  flutter build web --release --dart-define=GOOGLE_MAPS_API_KEY=YOUR_KEY
  ```
  (Or temporarily set `window.HONKLESS_GOOGLE_MAPS_API_KEY` in `Source-Code/web/index.html` — do not commit real keys.)
- **Android:** Add `GOOGLE_MAPS_API_KEY=YOUR_KEY` to `Source-Code/android/local.properties` (or set the `GOOGLE_MAPS_API_KEY` environment variable).
- **Required Google Cloud APIs:**
  - **Maps JavaScript API** (for Web / mobile browsers)
  - **Maps SDK for Android** (for Android native builds)
  - Billing must be enabled on the Google Cloud project, and HTTP referrer restrictions must include `https://saillaja26bsccs-wq.github.io/*`.
- If no Google Maps API key is configured (or if authentication fails), HonkLess displays a clear notice and automatically falls back to interactive **OpenStreetMap** with your live location and markers.

## Project Structure

- [`Source-Code/`](./Source-Code/) — Flutter application source code, docs, tests, and Android/web runners.
- [`docs/`](./docs/) — Project documentation and PRD.
- [`apk/`](./apk/) — Release APK output instructions.
- [`.github/workflows/deploy-pages.yml`](./.github/workflows/deploy-pages.yml) — Builds and deploys the Flutter web app to GitHub Pages.

## Run Locally

```powershell
cd Source-Code
flutter pub get
flutter run -d chrome --web-port=8080
```

For Android:

```powershell
cd Source-Code
flutter run
```