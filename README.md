# Spirex Analyzer

The latest uploaded Flutter Android project is preserved in [`spirex-remote/`](spirex-remote/README.md). GitHub Actions builds and tests that project, and publishes ARM APKs as build artifacts and a GitHub Release.

The repository's pre-existing Flutter app, PWA, Supabase configuration, assets, tests, and documentation have been retained in their original locations. The previous root README is preserved as [`README_PREVIOUS.md`](README_PREVIOUS.md). The new source is kept in a separate directory so replacing the build target does not overwrite earlier work.

## Current Android build

The build workflow runs inside `spirex-remote/` and executes `flutter pub get`, `flutter analyze`, `flutter test`, icon generation, and split-ABI APK build. The new app uses a deterministic local technical-analysis engine and Android's local speech engine; chart images are preview-only and are not uploaded. There is no in-app purchase or subscription integration.

See [`spirex-remote/README.md`](spirex-remote/README.md) for feature details, privacy behavior, data sources, and limitations. Public market-data services still require internet access and may apply their own availability or rate limits.

## Historical project

Files in the original repository root are intentionally kept unchanged as the historical implementation. They are not the current Android build target; the workflow builds the newest supplied source from `spirex-remote/`.
