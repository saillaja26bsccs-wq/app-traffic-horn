# HonkLess (`app-traffic-horn`)

HonkLess is a Flutter app that estimates surrounding traffic and horn noise, displays aggregated noisy hotspots and designated no-honking zones, and encourages quieter driving through transparent, non-monetary rewards.

## Live Web Preview

- **GitHub Pages:** https://saillaja26bsccs-wq.github.io/app-traffic-horn/

> **Note:** On the web preview, microphone capture and GPS location are unavailable (browser preview mode). Full sensor features require running the Android build on a real device.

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