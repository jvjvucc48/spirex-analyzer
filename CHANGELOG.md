# Changelog

## 2.0.0 — Phase 02 (branch v2)

Layered architecture: main.dart no longer owns the analysis pipeline.

### Added
- `lib/domain/interfaces/market_data_source.dart` — unified `MarketQuote` +
  `MarketDataSource` contract.
- `lib/data/providers/` — `BinanceSpotSource`, `YahooSource`, `GoldSource`.
- `lib/data/repositories/market_data_repository.dart` — source selection by
  symbol + 20-second quote cache.
- `lib/engines/indicators/indicator_engine.dart` — computes the snapshot and
  builds the evidence block (all numbers local).
- `lib/engines/multi_timeframe/mtf_engine.dart` — 15m/1h/4h/1d trends + RSI and
  an explicit alignment verdict (`bullish` / `bearish` / `mixed`).
- `lib/app/analysis/analysis_service.dart` — the whole staged pipeline
  (symbol → fetch → quality → indicators → MTF → AI → validator) returning an
  `AnalysisOutcome`.
- Tests: `trade_validator_test`, `data_quality_test`, `ai_schema_test`; CI now
  runs `flutter test` before building.

### Changed
- `main.dart` delegates analysis to `AnalysisService` and only handles
  persistence/UI; removed the duplicated Yahoo/gold branching and timeframe
  helpers.
- The evidence block now carries `MULTI-TIMEFRAME` + `ALIGNMENT`.

## 2.0.0 — Phase 01 (branch v2)

Analysis pipeline with independent diagnostics and arithmetic validation.

### Added
- `lib/core/analysis/diagnostics.dart` — stage timeline + error codes:
  `DATA_FETCH_FAILED`, `DATA_INVALID`, `AI_REQUEST_FAILED`, `AI_TIMEOUT`,
  `AI_RATE_LIMIT`, `AI_EMPTY_RESPONSE`, `AI_SCHEMA_INVALID`,
  `TRADE_VALIDATION_FAILED`, `NO_VALID_SETUP`, `NETWORK`, `UNKNOWN`.
- `lib/core/analysis/data_quality.dart` — candle gate: count, ordering,
  duplicates, gaps, OHLC consistency, freshness, volume, price drift.
- `lib/core/analysis/trade_validator.dart` — arithmetic gate: stop side and
  distance (ATR×1.5 / 0.5% floor / 2% ceiling, 0.5% expert), TP ordering,
  entry distance from price, computed R:R ≥ 1:2. Failures downgrade the plan to
  WAIT with explicit reasons.
- `lib/core/analysis/ai_schema.dart` — strict JSON contract + parser with
  markdown fallback.
- `lib/ui/diagnostics_sheet.dart` — bottom sheet showing every stage, code and
  detail; replaces the generic failure snackbar.

### Changed
- `ai_service.dart` now requests one JSON object, maps failures to the codes
  above, and keeps the markdown parser as a compatibility fallback.
- `main.dart` `_analyze` runs the staged pipeline: symbol → fetch → quality →
  indicators → AI → validation → result. Gold is rejected with `DATA_INVALID`
  until real gold candles exist (Phase 03).
- Version bumped to 2.0.0+10 on `v2`; the `v1.1.0` tag remains the rollback
  baseline.

### Notes
- Backend Edge Function sources are still not in the repository; the client keeps
  calling `spirex-ai` and reports its failures precisely.

## 1.1.0 — 2026-11-27

UI + trade logic overhaul, matching the design tokens and internal prompt
extracted from the real Spirex app.

### Design system
- Added the exact 8 fonts: `Cairo-Regular/SemiBold/Bold/ExtraBold/Black` and
  `ChakraPetch-Medium/SemiBold/Bold` (declared in `pubspec.yaml`; no
  `google_fonts` package). Arabic text uses Cairo, every number/price uses
  ChakraPetch.
- Added the extracted dark palette (`#030F0A` root, `#00E692` primary,
  `#C99A10` gold, `#C8102E` red, …) plus the light secondary theme, in
  `lib/core/colors.dart`.
- Default theme is dark; theme option is now داكن / فاتح / النظام.

### Trade logic (AI prompt)
- The AI prompt now embeds the extracted rule book: entry rules ("We enter
  when"), stop-loss math (ATR × 1.5, ≤ 2% / 0.5% expert), TP1/TP2 at 1:2 / 1:3,
  position sizing, the 0.5% pre-news cap, FVG / ICT / Playbook / Streak.
- Output contract changed to the real format: **BUY / SELL / WAIT**, grade
  **A / B**, confidence HIGH/MEDIUM/LOW, Playbook, إبطال الفكرة, الخلاصة,
  سبب الانتظار for WAIT.
- Persona-leak retry (`أنا سبايركس`, `أهلاً بك`, `أهلاً وسهلاً`, `كيف أقدر`,
  `وش تبي`) with up to 3 retries and 2s/4s/6s backoff on 429/500.
- Multi-timeframe analysis (1h / 4h / 1d trend + RSI) is included in the data
  snapshot, so the "≥ 2 of 3 timeframes" rule is appliable.

### Screens
- **Analysis**: rebuilt — symbol strip with live prices, 1h/4h/1d pills,
  عادي/قوي with gold star, 56px "تحليل الآن" CTA + free-reads subtitle, 4-stage
  stepper, full result card (badges, plan rows, R:R badges, chips, rationale,
  invalidation, conclusion, 3 action buttons), mini candlestick chart.
- **Market**: new — Fear & Greed gauge (0–100 arc), gold + indices strip via
  Yahoo Finance, CoinGecko top 10 with sparklines, headlines strip.
- **Screenshot analysis (new)**: image picker → AI chart read; text-description
  fallback if the backend rejects image content.
- **Watch (new)**: "راقب" saves the plan and the agent checks it every 5
  minutes; local notification on entry/stop/target hits; statuses الوكيل يراقب /
  الوكيل قيد التنفيذ / الوكيل قرأ.
- **Playbook (new)**: streak counter + per-setup win rate, usage and average
  R:R derived from history.
- **History**: now shows direction, grade, playbook and streak contribution;
  mark نجاح / خسارة per read (feeds the streak and playbook stats).
- **Settings**: language, theme, model, TTS, voice, risk preset, clear history,
  clear watchlist, about + version.

### Data & platform
- Added Yahoo Finance charts (`query1.finance.yahoo.com/v8/finance/chart`) for
  GBPUSD=X, EURUSD=X, USDJPY=X, ^GSPC, ^IXIC, ^DJI.
- Added `flutter_local_notifications` + `image_picker` dependencies.
- Android: POST_NOTIFICATIONS permission, core-library desugaring for the
  notifications plugin, app label "Spirex".
- Removed the old `google_fonts` dependency and the legacy tabs UI.
