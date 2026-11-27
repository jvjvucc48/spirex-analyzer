# Spirex Analyzer

An Arabic-first Flutter Android companion for market data, technical indicators
and structured AI-generated trade plans.

This release rebuilds the UI and trade logic to match the real Spirex app's
extracted design tokens and internal prompt: Cairo for all Arabic text,
ChakraPetch for all numbers, the neon-green/gold dark palette, BUY / SELL / WAIT
decisions, grade A / B setups, the "We enter when" rule book (R:R ≥ 1:2,
RSI extremes, FVG/order blocks, 0.5% expert risk cap before news), the agent
watcher (checks every 5 minutes), Playbook statistics and the Streak counter.

## What's inside

- **Analysis** — symbol strip (crypto + gold + forex + indices), 1h/4h/1d pills,
  عادي/قوي (PRO) modes, a 4-stage loading stepper, the full result card
  (plan rows, R:R badges, confidence, playbook, invalidation, conclusion) and a
  mini candlestick chart with an EMA20 overlay and volume bars.
- **Market** — Fear & Greed gauge, gold + indices strip (Yahoo Finance),
  CoinGecko top 10 with sparklines, latest headlines.
- **Screenshot analysis** — pick a TradingView / MT5 chart and let the AI read
  the pattern, trend and key levels; falls back to a written description if the
  backend rejects image content.
- **Watch** — "الوكيل يراقب": each watched plan is re-checked every 5 minutes
  against the live price; entry/stop/target hits fire a local notification.
- **Playbook** — win rate, usage count and average R:R per named setup, plus the
  winning streak (resets on WAIT or loss).
- **History** — every result is saved with direction, grade, playbook and
  streak contribution; mark each read as نجاح / خسارة.
- **Settings** — language, theme (dark/light/system), model, TTS on/off, voice,
  risk preset, clear history, clear watchlist.

## Data sources

Binance (crypto klines/ticker), gold-api (XAU spot), Yahoo Finance
(`query1.finance.yahoo.com/v8/finance/chart` for forex and indices), CoinGecko
(top coins), Alternative.me (Fear & Greed), CoinDesk RSS (headlines). The AI
and TTS calls go through the Supabase edge functions configured in
`lib/core/constants.dart`.

## Build

```sh
flutter pub get
flutter analyze
flutter build apk --release --split-per-abi
```

GitHub Actions builds split ARM APKs on every push to `main` and attaches them
to a generated GitHub Release.

## Notes

- The 5-minute watcher runs as a Dart timer while the app process is alive;
  watched plans and their statuses persist across restarts.
- The watcher uses local notifications (Android 13+ permission is requested
  after the disclaimer).
- Free-plan copy ("٣ قراءات سريعة يومياً") is a label; there is no server-side
  quota enforcement in this client.

## Financial risk

This software is informational and experimental. AI output may be inaccurate,
delayed or incomplete and is not financial advice or a recommendation to trade.
Verify all data independently; trading can result in loss of capital. Never
trade money you cannot afford to lose.

## License

MIT. See [LICENSE](LICENSE).
