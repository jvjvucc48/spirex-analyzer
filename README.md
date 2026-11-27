# Spirex Analyzer

An Arabic-first Flutter Android companion for market data, technical indicators and structured AI-generated analysis. The app gathers public market data, computes indicators locally, creates a compact market snapshot, requests a structured response from the configured backend, and stores analysis history on-device.

## Build

Install Flutter 3.24 or later and Android SDK (API 34), then run:

```sh
flutter pub get
flutter analyze
flutter build apk --release
```

GitHub Actions builds split ARM APKs on pushes to `main` and on manual dispatch; downloadable artifacts are attached to a generated GitHub Release.

## Configuration and privacy

The app uses public market-data APIs and the Supabase edge-function URL configured in `lib/core/constants.dart`. The Supabase anon key is a public client key, not a service-role credential. Keep server secrets off-device. History and preferences are stored locally. Network requests send market snapshots and prompts to the configured analysis backend.

## Financial risk

This software is informational and experimental. AI output may be inaccurate, delayed or incomplete and is not financial advice or a recommendation to trade. Verify all data independently; trading can result in loss of capital. Never trade money you cannot afford to lose.

## License

MIT. See [LICENSE](LICENSE).
