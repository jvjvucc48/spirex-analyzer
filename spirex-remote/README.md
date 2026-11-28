# Spirex Analyzer — Free Local Edition

An Arabic-first Flutter Android trading companion rebuilt from the supplied project. The app keeps its market screens, technical indicators, watchlist, history, playbook, notifications, and visual design while replacing paid cloud AI and speech endpoints with free on-device logic.

## What works

- **Market data and analysis:** public market-data endpoints provide Binance crypto quotes/candles, Yahoo Finance forex/index candles, gold spot quotes, CoinGecko listings, Alternative.me Fear & Greed, and CoinDesk headlines. Availability and rate limits are controlled by those providers and an internet connection is required for fresh market data.
- **Local trade plans:** deterministic technical rules run inside the app using RSI, MACD, ATR, pivot levels, volume, and multi-timeframe trend agreement. The local engine can return `BUY`, `SELL`, or `WAIT`, with risk levels and validation. It is not GPT, does not make a guaranteed forecast, and may return `WAIT` when the evidence is incomplete.
- **Privacy:** no model API, Supabase Edge Function, cloud TTS endpoint, API key, or subscription is used. Chart images can be previewed locally but are not uploaded. This release does not claim to interpret chart images; use symbol-based analysis instead.
- **Speech:** Android's installed TextToSpeech engine is used on-device. Arabic voice availability offline depends on the voice package installed on the phone.
- **Trade watch:** saved plans are checked every five minutes while the app process is alive. Entry alerts fire once, target 1 does not stop monitoring, and target 2 or stop loss completes the watch. This is not an Android background service; checks pause when the app is stopped or suspended.
- **App features:** symbol and timeframe selection, normal/pro local rule thresholds, analysis diagnostics, chart previews, local notifications, market dashboard, playbook statistics, persistent history, outcome marking, theme/language settings, risk preset, and watchlist.

There is no in-app purchase, paid tier, subscription, or sign-in requirement. External public market feeds can still change availability or impose their own rate limits.

## Build and test

The repository's GitHub Actions workflow builds this project from the `spirex-remote/` directory.

```sh
flutter pub get
flutter analyze
flutter test
flutter pub run flutter_launcher_icons
flutter build apk --release --split-per-abi
```

The ARM APKs are attached to the workflow release and uploaded as workflow artifacts. Release APKs are currently signed with Flutter's default debug signing configuration for personal installation/testing; configure your own keystore before distributing publicly or publishing to a store.

## Technical notes

- Minimum Android SDK: 23 (Android 6.0).
- Yahoo Finance timestamps are interpreted as Unix seconds (with explicit millisecond support); missing OHLC or time values are rejected rather than fabricated.
- Gold requests include the selected currency and only accept the XAU spot `price` field, not gram-level prices.
- Gold spot endpoint and pricing notes are documented in [API_REFERENCES.md](API_REFERENCES.md), with links to Gold API's official FAQ and documentation.
- Quality checks reject stale, inconsistent, unordered, or future-dated candles.
- This app provides informational tools, not investment advice. Trading can cause substantial losses; verify data and make decisions independently.

## License

MIT. See [LICENSE](LICENSE).
