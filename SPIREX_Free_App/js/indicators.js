/* SPIREX — مؤشرات فنية (رياضيات نقية، قابلة للاختبار في Node والمتصفح) */
(function (global, factory) {
  const mod = factory();
  if (typeof module !== "undefined" && module.exports) module.exports = mod;
  else global.SPXInd = mod;
})(typeof globalThis !== "undefined" ? globalThis : typeof self !== "undefined" ? self : typeof window !== "undefined" ? window : this, function () {
  "use strict";

  function sma(a, p) {
    const out = Array(a.length).fill(null);
    let sum = 0;
    for (let i = 0; i < a.length; i++) {
      sum += a[i];
      if (i >= p) sum -= a[i - p];
      if (i >= p - 1) out[i] = sum / p;
    }
    return out;
  }

  function ema(a, p) {
    const out = Array(a.length).fill(null);
    if (a.length < p) return out;
    const k = 2 / (p + 1);
    let prev = 0;
    for (let i = 0; i < p; i++) prev += a[i];
    prev /= p;
    out[p - 1] = prev;
    for (let i = p; i < a.length; i++) {
      prev = a[i] * k + prev * (1 - k);
      out[i] = prev;
    }
    return out;
  }

  function rsi(a, p = 14) {
    const out = Array(a.length).fill(null);
    if (a.length <= p) return out;
    let g = 0, l = 0;
    for (let i = 1; i <= p; i++) {
      const d = a[i] - a[i - 1];
      if (d > 0) g += d; else l -= d;
    }
    g /= p; l /= p;
    out[p] = l === 0 ? 100 : 100 - 100 / (1 + g / l);
    for (let i = p + 1; i < a.length; i++) {
      const d = a[i] - a[i - 1];
      g = (g * (p - 1) + Math.max(0, d)) / p;
      l = (l * (p - 1) + Math.max(0, -d)) / p;
      out[i] = l === 0 ? 100 : 100 - 100 / (1 + g / l);
    }
    return out;
  }

  function macd(a, fast = 12, slow = 26, sig = 9) {
    const eF = ema(a, fast), eS = ema(a, slow);
    const line = a.map((_, i) => (eF[i] != null && eS[i] != null ? eF[i] - eS[i] : null));
    const valid = line.filter((x) => x != null);
    const sigV = ema(valid, sig);
    const signal = Array(a.length).fill(null);
    let j = 0;
    line.forEach((v, i) => { if (v != null) signal[i] = sigV[j++]; });
    const hist = line.map((v, i) => (v != null && signal[i] != null ? v - signal[i] : null));
    return { line, signal, hist };
  }

  function atr(cs, p = 14) {
    if (!cs.length) return [];
    const tr = cs.map((c, i) => {
      const pc = i === 0 ? c.c : cs[i - 1].c;
      return Math.max(c.h - c.l, Math.abs(c.h - pc), Math.abs(c.l - pc));
    });
    const seed = sma(tr, p);
    const out = seed.slice();
    for (let i = p; i < tr.length; i++) {
      if (out[i - 1] != null) out[i] = (out[i - 1] * (p - 1) + tr[i]) / p;
    }
    return out;
  }

  function boll(a, p = 20, m = 2) {
    const mid = sma(a, p);
    return mid.map((v, i) => {
      if (v == null) return null;
      let s = 0;
      for (let j = i - p + 1; j <= i; j++) s += (a[j] - v) ** 2;
      const sd = Math.sqrt(s / p);
      return { mid: v, upper: v + m * sd, lower: v - m * sd };
    });
  }

  function mfi(cs, p = 14) {
    const out = Array(cs.length).fill(null);
    const tp = cs.map((c) => (c.h + c.l + c.c) / 3);
    for (let i = p; i < cs.length; i++) {
      let pos = 0, neg = 0;
      for (let j = i - p + 1; j <= i; j++) {
        const flow = tp[j] * cs[j].v;
        if (tp[j] > tp[j - 1]) pos += flow;
        else if (tp[j] < tp[j - 1]) neg += flow;
      }
      out[i] = neg === 0 ? 100 : 100 - 100 / (1 + pos / neg);
    }
    return out;
  }

  function roc(a, p = 12) {
    return a.map((v, i) => (i < p || a[i - p] === 0 ? null : ((v - a[i - p]) / a[i - p]) * 100));
  }

  /* نقاط انعكاس محلية (قيعان/قمم) بنافذة يسار/يمين */
  function swings(cs, left = 3, right = 3) {
    const highs = [], lows = [];
    for (let i = left; i < cs.length - right; i++) {
      let isH = true, isL = true;
      for (let j = i - left; j <= i + right; j++) {
        if (j === i) continue;
        if (cs[j].h >= cs[i].h) isH = false;
        if (cs[j].l <= cs[i].l) isL = false;
      }
      if (isH) highs.push({ i, price: cs[i].h });
      if (isL) lows.push({ i, price: cs[i].l });
    }
    return { highs, lows };
  }

  /* دمج المستويات المتقاربة (نطاق تسامح %) */
  function clusterLevels(levels, price, tol = 0.007) {
    const norm = levels.map((x) => (typeof x === "number" ? { price: x, n: 1 } : { price: x.price, n: x.n || 1 }));
    const sorted = norm.slice().sort((a, b) => a.price - b.price);
    const out = [];
    for (const lv of sorted) {
      const last = out[out.length - 1];
      if (last && Math.abs(lv.price - last.price) / price <= tol) {
        last.price = (last.price * last.n + lv.price * lv.n) / (last.n + lv.n);
        last.n += lv.n;
      } else out.push({ price: lv.price, n: lv.n });
    }
    return out;
  }

  /* دعم ومقاومة: قمم/قيعان محلية + أعلى/أدنى نطاق */
  function srLevels(cs, price) {
    const { highs, lows } = swings(cs, 3, 3);
    const rangeHi = Math.max(...cs.slice(-40).map((c) => c.h));
    const rangeLo = Math.min(...cs.slice(-40).map((c) => c.l));
    const pivots = [
      ...highs.slice(-12).map((p) => p.price),
      ...lows.slice(-12).map((p) => p.price),
      rangeHi, rangeLo,
    ];
    const clustered = clusterLevels(pivots, price, 0.007);
    const supports = clustered.filter((x) => x.price < price).sort((a, b) => b.price - a.price).slice(0, 3).map((x) => x.price);
    const resistances = clustered.filter((x) => x.price > price).sort((a, b) => a.price - b.price).slice(0, 3).map((x) => x.price);
    return { supports, resistances, rangeHi, rangeLo };
  }

  /* فيبوناتشي بين قاع وقمة */
  function fib(hi, lo) {
    const diff = hi - lo;
    return {
      levels: [0.236, 0.382, 0.5, 0.618, 0.786].map((r) => ({ r, price: hi - diff * r })),
      extensions: [1.272, 1.618].map((r) => ({ r, price: lo + diff * r })),
      hi, lo,
    };
  }

  /* فجوة القيمة العادلة FVG (3 شموع) */
  function fvg(cs) {
    const bull = [], bear = [];
    for (let i = 2; i < cs.length; i++) {
      if (cs[i - 2].h < cs[i].l) bull.push({ from: i - 2, top: cs[i].l, bottom: cs[i - 2].h });
      if (cs[i - 2].l > cs[i].h) bear.push({ from: i - 2, top: cs[i - 2].l, bottom: cs[i].h });
    }
    return { bull, bear };
  }

  /* تباعد RSI على آخر نافذة */
  function rsiDivergence(cs, r) {
    let bull = false, bear = false;
    const win = cs.length > 40 ? cs.length - 40 : 0;
    for (let i = cs.length - 1; i > win + 10; i--) {
      for (let j = i - 3; j > win; j--) {
        if (cs[i].l < cs[j].l && r[i] != null && r[j] != null && r[i] > r[j]) bull = true;
        if (cs[i].h > cs[j].h && r[i] != null && r[j] != null && r[i] < r[j]) bear = true;
      }
    }
    return { bull, bear };
  }

  /* انضغاط بولينجر (أضيق نطاق في النافذة) */
  function squeeze(b, n = 20, windowLen = 60) {
    const start = Math.max(0, b.length - windowLen);
    const bw = [];
    for (let i = start; i < b.length; i++) {
      if (b[i] && b[i].mid) bw.push((b[i].upper - b[i].lower) / b[i].mid);
    }
    if (bw.length < n) return false;
    const recent = bw.slice(-n);
    const minRecent = Math.min(...recent);
    const allMin = Math.min(...bw);
    return minRecent <= allMin * 1.02;
  }

  return { sma, ema, rsi, macd, atr, boll, mfi, roc, swings, clusterLevels, srLevels, fib, fvg, rsiDivergence, squeeze };
});
