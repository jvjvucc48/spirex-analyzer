# Changelog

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

## 2.0.0 — 2026-11-27

### Analysis and validation
- Standardized EMA warm-up using an initial SMA seed.
- Added ADX, Stochastic RSI, session VWAP, and volume SMA calculations.
- Added OHLC/time-series data quality checks and a heuristic market-regime classifier.
- Added candle-derived BOS, FVG, equal-high/low and liquidity-sweep observations plus an approximate typical-price volume profile; these are heuristics, not tick-level volume-at-price or institutional order-flow evidence.
- Added strict BUY/SELL trade validation, directionally correct stop/target checks, a minimum computed 1:2 R:R, and preset stop-distance caps. AI-provided R:R is replaced by the independently calculated value.
- Increased the analysis context from six to up to 120 timestamped candles and added market-structure context.
- Gold now uses XAU/USD OHLC candles rather than a live quote-only analysis.

### Market coverage and AI
- Added a persistent Spot/Futures selector and Binance USD-M Futures klines, ticker, funding-rate and open-interest context.
- Kept Spot and Futures data paths separate, including multi-timeframe requests.
- Added DeepSeek model choices alongside OpenAI-compatible models.
- Added a new Supabase Edge Function with optional independent reviewer pass and server-side provider secrets.
- Improved AI response extraction and HTTP/empty-response diagnostics.

### Simulation and persistence foundation
- Added deterministic Backtesting and Paper Trading services with conservative stop-first handling when stop and target touch within the same OHLC candle.
- Added Supabase migration schema for snapshots, analyses, backtests and paper trades with row-level security.
- Added unit tests for the new calculation and validation services.

See `README_V2_AR.md` for deployment instructions and the explicitly unfinished integrations/limitations.
