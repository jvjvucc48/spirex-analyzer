/* SPIREX — مصادر البيانات المجانية: كريبتو/ذهب/فوركس/مؤشرات */
(function (global, factory) {
  const mod = factory();
  if (typeof module !== "undefined" && module.exports) module.exports = mod;
  else global.SPXData = mod;
})(typeof globalThis !== "undefined" ? globalThis : typeof self !== "undefined" ? self : typeof window !== "undefined" ? window : this, function () {
  "use strict";
  const BINANCE = "https://api.binance.com/api/v3";
  const YAHOO = "https://query1.finance.yahoo.com/v8/finance/chart";
  const UA = "Mozilla/5.0 (Linux; Android 12) AppleWebKit/537.36";

  async function getJSON(url, timeout = 15000) {
    const ctl = new AbortController();
    const t = setTimeout(() => ctl.abort(), timeout);
    try {
      const r = await fetch(url, { headers: { "User-Agent": UA }, signal: ctl.signal });
      if (!r.ok) throw new Error(`HTTP ${r.status}`);
      return await r.json();
    } finally { clearTimeout(t); }
  }

  /* فهرس الأسواق */
  const MARKETS = {
    crypto: { label: "كريبتو", hint: "Binance Spot عام" },
    gold: { label: "ذهب", hint: "spot من gold-api + شموع GC=F" },
    forex: { label: "فوركس", hint: "Yahoo Finance" },
    index: { label: "مؤشرات", hint: "Yahoo Finance" },
  };

  const CATALOG = {
    crypto: [
      { s: "BTCUSDT", n: "Bitcoin", d: "BTC" }, { s: "ETHUSDT", n: "Ethereum", d: "ETH" },
      { s: "SOLUSDT", n: "Solana", d: "SOL" }, { s: "BNBUSDT", n: "BNB", d: "BNB" },
      { s: "XRPUSDT", n: "XRP", d: "XRP" }, { s: "ADAUSDT", n: "Cardano", d: "ADA" },
      { s: "DOGEUSDT", n: "Dogecoin", d: "DOGE" }, { s: "AVAXUSDT", n: "Avalanche", d: "AVAX" },
      { s: "LINKUSDT", n: "Chainlink", d: "LINK" }, { s: "LTCUSDT", n: "Litecoin", d: "LTC" },
    ],
    gold: [{ s: "XAU", n: "الذهب (أونصة)", d: "XAU/USD" }],
    forex: [
      { s: "EURUSD=X", n: "يورو / دولار", d: "EUR/USD" }, { s: "GBPUSD=X", n: "إسترليني / دولار", d: "GBP/USD" },
      { s: "USDJPY=X", n: "دولار / ين", d: "USD/JPY" }, { s: "USDCHF=X", n: "دولار / فرنك", d: "USD/CHF" },
      { s: "AUDUSD=X", n: "أسترالي / دولار", d: "AUD/USD" }, { s: "USDCAD=X", n: "دولار / كندي", d: "USD/CAD" },
      { s: "EURGBP=X", n: "يورو / إسترليني", d: "EUR/GBP" }, { s: "USDTRY=X", n: "دولار / ليرة", d: "USD/TRY" },
    ],
    index: [
      { s: "^GSPC", n: "S&P 500", d: "SPX" }, { s: "^IXIC", n: "ناسداك المركب", d: "IXIC" },
      { s: "^NDX", n: "ناسداك 100", d: "NDX" }, { s: "^DJI", n: "داو جونز", d: "DJI" },
      { s: "^N225", n: "نيكاي 225", d: "N225" }, { s: "^FTSE", n: "فوتسي 100", d: "FTSE" },
      { s: "^GDAXI", n: "داكس 40", d: "DAX" },
    ],
  };

  /* نطاق Yahoo حسب الإطار */
  function yahooRange(interval) {
    if (interval === "1d") return "1y";
    if (interval === "1h" || interval === "4h") return "3mo";
    return "1mo";
  }

  /* تجميع شموع 1h إلى 4h */
  function aggregate(cs, n = 4) {
    const out = [];
    for (let i = 0; i < cs.length; i += n) {
      const chunk = cs.slice(i, i + n);
      if (chunk.length < n) break;
      out.push({
        t: chunk[0].t, o: chunk[0].o, h: Math.max(...chunk.map((x) => x.h)),
        l: Math.min(...chunk.map((x) => x.l)), c: chunk[chunk.length - 1].c,
        v: chunk.reduce((s, x) => s + x.v, 0),
      });
    }
    return out;
  }

  /* شموع كريبتو من Binance مع بديل Yahoo */
  async function cryptoKlines(symbol, interval, limit = 240) {
    try {
      const raw = await getJSON(`${BINANCE}/klines?symbol=${symbol}&interval=${interval}&limit=${limit}`);
      return raw.map((k) => ({ t: k[0], o: +k[1], h: +k[2], l: +k[3], c: +k[4], v: +k[5] }));
    } catch (e) {
      // بديل: Yahoo (أسماء بدون USDT)
      const ys = symbol.replace("USDT", "-USD");
      return yahooKlines(ys, interval);
    }
  }

  /* شموع من Yahoo (ذهب/فوركس/مؤشرات) */
  async function yahooKlines(symbol, interval) {
    const range = yahooRange(interval);
    const yInterval = interval === "4h" ? "1h" : interval;
    const j = await getJSON(`${YAHOO}/${encodeURIComponent(symbol)}?interval=${yInterval}&range=${range}`);
    const res = j.chart && j.chart.result && j.chart.result[0];
    if (!res || !res.timestamp || !res.timestamp.length) throw new Error("لا توجد بيانات لهذا الرمز");
    const q = res.indicators.quote[0];
    let cs = res.timestamp.map((t, i) => ({
      t: t * 1000,
      o: q.open[i] != null ? +q.open[i] : null,
      h: +q.high[i], l: +q.low[i],
      c: q.close[i] != null ? +q.close[i] : null,
      v: q.volume[i] != null ? +q.volume[i] : 0,
    }));
    // إصلاح القيم الفارغة (جلسات مغلقة)
    let prev = null;
    cs = cs.map((x) => {
      if (x.o == null) x.o = prev != null ? prev.c : x.c;
      if (x.c == null) x.c = prev != null ? prev.c : x.o;
      prev = x; return x;
    }).filter((x) => x.o != null && x.c != null && !isNaN(x.o));
    if (interval === "4h") cs = aggregate(cs, 4);
    return cs;
  }

  /* شموع الذهب: GC=F آجلة (تقريبية للـ spot) */
  async function goldKlines(interval) {
    return yahooKlines("GC=F", interval);
  }

  /* الشموع العامة حسب السوق */
  async function klines(market, symbol, interval) {
    if (market === "crypto") return cryptoKlines(symbol, interval);
    if (market === "gold") return goldKlines(interval);
    return yahooKlines(symbol, interval);
  }

  /* سعر الذهب اللحظي */
  async function goldPrice() {
    const j = await getJSON("https://api.gold-api.com/price/XAU");
    return { price: j.price, updatedAt: j.updatedAt };
  }

  /* مؤشر الخوف والطمع */
  async function fearGreed() {
    const j = await getJSON("https://api.alternative.me/fng/?limit=1");
    const d = j.data[0];
    return { value: +d.value, label: d.value_classification, timeUntilUpdate: d.time_until_update };
  }

  /* تيكرات Binance 24h */
  async function binanceTickers() {
    return getJSON(`${BINANCE}/ticker/24hr`);
  }

  /* أعلى 12 حسب القيمة السوقية (CoinGecko) */
  async function coingeckoMarkets(perPage = 12) {
    return getJSON(`https://api.coingecko.com/api/v3/coins/markets?vs_currency=usd&order=market_cap_desc&per_page=${perPage}&page=1&sparkline=false`);
  }

  /* الرائج (CoinGecko) */
  async function coingeckoTrending() {
    const j = await getJSON("https://api.coingecko.com/api/v3/search/trending");
    return (j.coins || []).slice(0, 10).map((x) => ({
      name: x.item.name, symbol: (x.item.symbol || "").toUpperCase(),
      rank: x.item.market_cap_rank, img: x.item.small,
    }));
  }

  /* أسعار لحظية لمجموعة رموز Yahoo */
  async function yahooQuotes(symbols) {
    const out = {};
    await Promise.all(symbols.map(async (s) => {
      try {
        const j = await getJSON(`${YAHOO}/${encodeURIComponent(s)}?interval=1d&range=2d`);
        const res = j.chart && j.chart.result && j.chart.result[0];
        if (!res) return;
        const meta = res.meta;
        out[s] = {
          price: meta.regularMarketPrice,
          prevClose: res.meta.chartPreviousClose != null ? res.meta.chartPreviousClose : res.meta.previousClose,
          name: meta.shortName || s,
        };
      } catch (e) { out[s] = null; }
    }));
    return out;
  }

  return { MARKETS, CATALOG, klines, goldPrice, fearGreed, binanceTickers, coingeckoMarkets, coingeckoTrending, yahooQuotes, yahooKlines, aggregate, getJSON };
});
