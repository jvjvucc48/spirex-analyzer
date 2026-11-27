/* SPIREX — رسم الشارت: شموع، EMA20، دعم/مقاومة، فيبوناتشي، FVG، حجم */
(function (global, factory) {
  const mod = factory();
  if (typeof module !== "undefined" && module.exports) module.exports = mod;
  else global.SPXChart = mod;
})(typeof globalThis !== "undefined" ? globalThis : typeof self !== "undefined" ? self : typeof window !== "undefined" ? window : this, function () {
  "use strict";

  const GREEN = "#00e692", RED = "#ff647c", GOLD = "#c99a10", ORANGE = "#e07010";
  const MUTED = "rgba(255,255,255,0.40)";

  function setup(canvas, h) {
    const dpr = window.devicePixelRatio || 1;
    const w = canvas.clientWidth || 320;
    canvas.width = w * dpr; canvas.height = h * dpr;
    const ctx = canvas.getContext("2d");
    ctx.scale(dpr, dpr);
    return { ctx, w, h };
  }

  function fmtP(price) {
    if (price >= 1000) return price.toFixed(0);
    if (price >= 100) return price.toFixed(1);
    if (price >= 1) return price.toFixed(3);
    return price.toFixed(5);
  }

  function draw(canvas, cs, extra) {
    const { ctx, w, h } = setup(canvas, 260);
    const priceH = 200, volH = 34;
    if (!cs || cs.length < 5) {
      ctx.fillStyle = MUTED; ctx.font = "11px Cairo, sans-serif";
      ctx.fillText("بانتظار البيانات", 10, h / 2);
      return;
    }
    const data = cs.slice(-90);
    const min = Math.min(...data.map((x) => x.l)), max = Math.max(...data.map((x) => x.h));
    const pad = (max - min) * 0.1 || 1, low = min - pad, high = max + pad;
    const y = (v) => priceH - 10 - ((v - low) / (high - low)) * (priceH - 24);
    const step = w / data.length;

    // شبكة
    ctx.strokeStyle = "rgba(255,255,255,0.05)"; ctx.lineWidth = 1; ctx.font = "9px 'Chakra Petch', sans-serif";
    for (let i = 0; i <= 4; i++) {
      const yy = 4 + (i * (priceH - 14)) / 4;
      ctx.beginPath(); ctx.moveTo(0, yy); ctx.lineTo(w, yy); ctx.stroke();
      ctx.fillStyle = MUTED; ctx.fillText(fmtP(high - (i * (high - low)) / 4), w - 44, yy - 3);
    }

    // مناطق FVG
    (extra && extra.fvgZones || []).forEach((z) => {
      ctx.fillStyle = z.dir === "bull" ? "rgba(0,230,146,0.08)" : "rgba(255,100,124,0.08)";
      const i0 = z.from - (cs.length - 90);
      const x0 = Math.max(0, i0) * step, x1 = w;
      ctx.fillRect(x0, y(z.top), x1 - x0, Math.max(2, y(z.bottom) - y(z.top)));
    });

    // دعم/مقاومة
    const drawLevels = (levels, color, dash) => {
      levels.forEach((lv) => {
        const yy = y(lv);
        ctx.strokeStyle = color; ctx.setLineDash(dash); ctx.lineWidth = 1;
        ctx.beginPath(); ctx.moveTo(0, yy); ctx.lineTo(w, yy); ctx.stroke();
        ctx.setLineDash([]);
        ctx.fillStyle = color; ctx.fillText(fmtP(lv), 4, yy - 3);
      });
    };
    if (extra) {
      drawLevels(extra.supports || [], GREEN, [5, 5]);
      drawLevels(extra.resistances || [], RED, [5, 5]);
    }

    // فيبوناتشي
    if (extra && extra.fib) {
      const f = extra.fib;
      const yh = y(f.hi), yl = y(f.lo);
      ctx.strokeStyle = "rgba(201,154,16,0.25)"; ctx.lineWidth = 1;
      ctx.beginPath(); ctx.moveTo(0, yh); ctx.lineTo(w, yh); ctx.stroke();
      ctx.beginPath(); ctx.moveTo(0, yl); ctx.lineTo(w, yl); ctx.stroke();
      ctx.fillStyle = GOLD; ctx.font = "8px 'Chakra Petch', sans-serif";
      ctx.fillText(fmtP(f.hi), 30, yh - 3); ctx.fillText(fmtP(f.lo), 30, yl + 9);
    }

    // شموع
    data.forEach((c, i) => {
      const x = i * step + step / 2, up = c.c >= c.o;
      ctx.strokeStyle = up ? GREEN : RED; ctx.fillStyle = up ? GREEN : RED;
      ctx.lineWidth = 1;
      ctx.beginPath(); ctx.moveTo(x, y(c.h)); ctx.lineTo(x, y(c.l)); ctx.stroke();
      const top = y(Math.max(c.o, c.c)), bottom = y(Math.min(c.o, c.c));
      ctx.fillRect(x - step * 0.3, top, Math.max(1.5, step * 0.6), Math.max(1, bottom - top));
      // حجم
      const vmax = Math.max(...data.map((k) => k.v));
      const vh = (c.v / vmax) * volH;
      ctx.fillStyle = up ? "rgba(0,230,146,0.35)" : "rgba(255,100,124,0.35)";
      ctx.fillRect(x - step * 0.3, h - 6 - vh, Math.max(1.5, step * 0.6), vh);
    });

    // EMA20
    if (extra && extra.ema20 && extra.ema20.length) {
      ctx.strokeStyle = GOLD; ctx.lineWidth = 1.4; ctx.beginPath();
      let started = false;
      extra.ema20.slice(-90).forEach((v, i) => {
        if (v == null) return;
        const x = i * step + step / 2, yy = y(v);
        if (!started) { ctx.moveTo(x, yy); started = true; } else ctx.lineTo(x, yy);
      });
      ctx.stroke();
      ctx.fillStyle = GOLD; ctx.font = "8px 'Chakra Petch', sans-serif";
      ctx.fillText("EMA20", w - 34, 12);
    }

    // آخر سعر
    const lp = data[data.length - 1];
    const ly = y(lp.c), up2 = lp.c >= lp.o;
    ctx.strokeStyle = up2 ? GREEN : RED; ctx.setLineDash([3, 3]);
    ctx.beginPath(); ctx.moveTo(0, ly); ctx.lineTo(w, ly); ctx.stroke(); ctx.setLineDash([]);
    ctx.fillStyle = up2 ? GREEN : RED;
    ctx.fillRect(w - 48, ly - 9, 48, 13);
    ctx.fillStyle = "#062117"; ctx.font = "bold 9px 'Chakra Petch', sans-serif";
    ctx.fillText(fmtP(lp.c), w - 44, ly + 1);
  }

  return { draw, fmtP };
});
