# API reference notes

The app uses `GET https://api.gold-api.com/price/XAU/USD` for a live USD spot quote and does not call paid history or OHLC endpoints. Gold API's official FAQ states that real-time `/price` requests require no API key, are free, and return spot prices per troy ounce. The same FAQ recommends caching because prices update every 30 seconds; the app's quote cache uses a 30-second TTL. The app gets historical/intraday candles separately from Yahoo Finance.

Sources checked 2026-11-28:

- Gold API FAQ: https://gold-api.com/faqs
- Gold API documentation: https://gold-api.com/docs
