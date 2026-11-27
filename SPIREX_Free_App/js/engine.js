/* SPIREX — محرك القرارات: القواعد، البلايبوكس، الدخول/الوقف/الأهداف، الأخبار */
(function (global, factory) {
  const mod = factory(typeof global !== "undefined" && global.SPXInd ? global.SPXInd : (typeof module !== "undefined" ? require("./indicators.js") : null));
  if (typeof module !== "undefined" && module.exports) module.exports = mod;
  else global.SPXEngine = mod;
})(typeof globalThis !== "undefined" ? globalThis : typeof self !== "undefined" ? self : typeof window !== "undefined" ? window : this, function (I) {
  "use strict";

  /* مواعيد الأخبار عالية الأثر (متكررة، تُحسب ديناميكياً) */
  function upcomingNews(now = new Date()) {
    const events = [];
    const y = now.getFullYear(), m = now.getMonth();
    // NFP: أول جمعة من كل شهر 12:30 UTC
    const firstFriday = new Date(Date.UTC(y, m, 1));
    firstFriday.setUTCDate(firstFriday.getUTCDate() + ((5 - firstFriday.getUTCDay() + 7) % 7));
    events.push({ name: "الوظائف غير الزراعية NFP (الولايات المتحدة)", time: new Date(Date.UTC(y, m, firstFriday.getUTCDate(), 12, 30)), impact: 3 });
    // CPI: ثاني أسبوع من الشهر، الأربعاء 12:30 UTC (تقريبي تعليمي)
    const cpi = new Date(Date.UTC(y, m, 10));
    cpi.setUTCDate(cpi.getUTCDate() + ((3 - cpi.getUTCDay() + 7) % 7));
    if (cpi.getUTCDate() < 8) cpi.setUTCDate(cpi.getUTCDate() + 7);
    events.push({ name: "مؤشر أسعار المستهلك CPI (الولايات المتحدة)", time: new Date(Date.UTC(y, m, cpi.getUTCDate(), 12, 30)), impact: 3 });
    // FOMC: منتصف الشهر تقريباً (تعليمي)
    const fomc = new Date(Date.UTC(y, m, 15));
    fomc.setUTCDate(fomc.getUTCDate() + ((3 - fomc.getUTCDay() + 7) % 7));
    events.push({ name: "قرار الفائدة FOMC", time: new Date(Date.UTC(y, m, fomc.getUTCDate(), 18, 0)), impact: 3 });
    // ECB: منتصف الشهر
    const ecb = new Date(Date.UTC(y, m, 14));
    ecb.setUTCDate(ecb.getUTCDate() + ((4 - ecb.getUTCDay() + 7) % 7));
    events.push({ name: "قرار الفائدة ECB (أوروبا)", time: new Date(Date.UTC(y, m, ecb.getUTCDate(), 12, 15)), impact: 2 });
    // OPEC: أول يوم أحد/خميس تعليمي
    const opec = new Date(Date.UTC(y, m, 8));
    events.push({ name: "اجتماع أوبك+ (النفط)", time: new Date(Date.UTC(y, m, opec.getUTCDate(), 10, 0)), impact: 2 });
    return events.sort((a, b) => a.time - b.time);
  }

  /* هل نحن قرب خبر عالي الأثر؟ نافذة 3 ساعات قبل حتى 1 ساعة بعد */
  function newsProximity(now = new Date()) {
    const evs = upcomingNews(now);
    for (const ev of evs) {
      const d = ev.time - now;
      if (d > -3600e3 && d < 3 * 3600e3) return { near: true, event: ev, inMinutes: Math.round(d / 60000) };
    }
    const next = evs.find((e) => e.time > now);
    return { near: false, next };
  }

  /* عتبات مهمة حسب السعر (رقم عشري معقول) */
  function decimals(price) {
    if (price >= 1000) return 1;
    if (price >= 10) return 3;
    if (price >= 1) return 4;
    return 6;
  }
  function roundTo(price, d) { return +price.toFixed(d); }

  /* حساب خطة الصفقة: دخول/وقف/أهداف/R:R */
  function tradePlan(a, dir) {
    const price = a.price, d = decimals(price), atr = a.atr || price * 0.005;
    const { supports, resistances } = a.sr;
    const s1 = supports[0], s2 = supports[1] || s1 - atr, r1 = resistances[0], r2 = resistances[1] || r1 + atr;
    if (dir === "BUY") {
      const pull = s1 && price > s1 ? Math.max(s1, price - 1.2 * atr) : price;
      const entry = roundTo(Math.max(pull, price - 0.8 * atr), d);
      const stop = roundTo(Math.min(s1 ? s1 - 0.25 * atr : entry - 1.5 * atr, entry - 1.2 * atr), d);
      let t1 = r1 && r1 > entry ? r1 : entry + 2 * (entry - stop);
      if ((t1 - entry) / (entry - stop) < 1.5) t1 = entry + 2 * (entry - stop);
      let t2 = r2 && r2 > t1 ? r2 : entry + 3 * (entry - stop);
      const rr1 = (t1 - entry) / (entry - stop), rr2 = (t2 - entry) / (entry - stop);
      return { entry, stop, t1: roundTo(t1, d), t2: roundTo(t2, d), rr1, rr2 };
    }
    if (dir === "SELL") {
      const pull = r1 && price < r1 ? Math.min(r1, price + 1.2 * atr) : price;
      const entry = roundTo(Math.min(pull, price + 0.8 * atr), d);
      const stop = roundTo(Math.max(r1 ? r1 + 0.25 * atr : entry + 1.5 * atr, entry + 1.2 * atr), d);
      let t1 = s1 && s1 < entry ? s1 : entry - 2 * (stop - entry);
      if ((entry - t1) / (stop - entry) < 1.5) t1 = entry - 2 * (stop - entry);
      let t2 = s2 && s2 < t1 ? s2 : entry - 3 * (stop - entry);
      const rr1 = (entry - t1) / (stop - entry), rr2 = (entry - t2) / (stop - entry);
      return { entry, stop, t1: roundTo(t1, d), t2: roundTo(t2, d), rr1, rr2 };
    }
    return { entry: null, stop: null, t1: null, t2: null, rr1: 0, rr2: 0 };
  }

  /* كشف البلايبوكس (10 أنماط) */
  function detectPlaybooks(cs, r, b, m, ind) {
    const last = cs.length - 1, c = cs.map((x) => x.c), h = cs.map((x) => x.h), l = cs.map((x) => x.l);
    const price = c[last], e20 = ind.e20, e50 = ind.e50;
    const found = [];
    const range20h = Math.max(...h.slice(-20)), range20l = Math.min(...l.slice(-20));
    const range30h = Math.max(...h.slice(-30)), range30l = Math.min(...l.slice(-30));
    const uptrend = e20[last] > e50[last] && price > e20[last];
    const downtrend = e20[last] < e50[last] && price < e20[last];

    // 1) FVG fill
    const fv = I.fvg(cs);
    const lastBull = fv.bull[fv.bull.length - 1];
    if (lastBull && last - lastBull.from < 12 && l[last] <= lastBull.top && c[last] > lastBull.top) {
      found.push({ name: "ارتداد من فجوة القيمة العادلة (FVG)", dir: "BUY", pct: 85, desc: "السعر أعاد ملء فجوة شرائية وأغلق فوقها — استمرار صاعد محتمل." });
    }
    const lastBear = fv.bear[fv.bear.length - 1];
    if (lastBear && last - lastBear.from < 12 && h[last] >= lastBear.bottom && c[last] < lastBear.bottom) {
      found.push({ name: "ارتداد من فجوة القيمة العادلة (FVG)", dir: "SELL", pct: 85, desc: "السعر أعاد ملء فجوة بيعية وأغلق تحتها — استمرار هابط محتمل." });
    }

    // 2) اختراق + إعادة اختبار
    if (c[last] > range20h && l.slice(-3).some((x) => Math.abs(x - range20h) / range20h < 0.004)) {
      found.push({ name: "اختراق وإعادة اختبار (Breakout Retest)", dir: "BUY", pct: 80, desc: "كسر القمة ثم إعادة اختبارها كدعم." });
    }
    if (c[last] < range20l && h.slice(-3).some((x) => Math.abs(x - range20l) / range20l < 0.004)) {
      found.push({ name: "اختراق وإعادة اختبار (Breakout Retest)", dir: "SELL", pct: 80, desc: "كسر القاع ثم إعادة اختباره كمقاومة." });
    }

    // 3) امتصاص السيولة (ذيل تحت القاع ثم إغلاق أعلاه)
    if (l[last] < range20l && c[last] > range20l) found.push({ name: "امتصاص سيولة تحت القاع (Liquidity Grab)", dir: "BUY", pct: 82, desc: "ذيل اخترق القاع لجمع وقف الخسارة ثم أغلق أعلاه — انعكاس محتمل." });
    if (h[last] > range20h && c[last] < range20h) found.push({ name: "امتصاص سيولة فوق القمة (Liquidity Grab)", dir: "SELL", pct: 82, desc: "ذيل اخترق القمة ثم أغلق تحتها — انعكاس محتمل." });

    // 4) ارتداد من EMA20
    if (uptrend && l.slice(-3).some((x) => Math.abs(x - e20[last]) / e20[last] < 0.005) && c[last] > e20[last]) {
      found.push({ name: "ارتداد من المتوسط EMA20", dir: "BUY", pct: 78, desc: "اتجاه صاعد والسعر لمس EMA20 وارتد." });
    }
    if (downtrend && h.slice(-3).some((x) => Math.abs(x - e20[last]) / e20[last] < 0.005) && c[last] < e20[last]) {
      found.push({ name: "ارتداد من المتوسط EMA20", dir: "SELL", pct: 78, desc: "اتجاه هابط والسعر لمس EMA20 وارتد." });
    }

    // 5) تباعد RSI
    const div = I.rsiDivergence(cs, r);
    if (div.bull && c[last] > c[last - 1]) found.push({ name: "تباعد إيجابي على RSI", dir: "BUY", pct: 75, desc: "قاع سعري أدنى مع قاع RSI أعلى — ضعف في الزخم الهابط." });
    if (div.bear && c[last] < c[last - 1]) found.push({ name: "تباعد سلبي على RSI", dir: "SELL", pct: 75, desc: "قمة سعرية أعلى مع قمة RSI أدنى — ضعف في الزخم الصاعد." });

    // 6) تقاطع MACD حديث
    const hist = m.hist.filter((x) => x != null);
    if (hist.length > 4) {
      const h0 = hist[hist.length - 1], h1 = hist[hist.length - 2], h2 = hist[hist.length - 3];
      if (h0 > 0 && h1 <= 0) found.push({ name: "تقاطع MACD صاعد حديث", dir: "BUY", pct: 72, desc: "الهيستوجرام انقلب إيجابياً في آخر شمعتين." });
      if (h0 < 0 && h1 >= 0) found.push({ name: "تقاطع MACD هابط حديث", dir: "SELL", pct: 72, desc: "الهيستوجرام انقلب سلبياً في آخر شمعتين." });
      if (h0 > h1 && h1 > h2 && h0 > 0) found.push({ name: "زخم MACD متصاعد", dir: "BUY", pct: 66, desc: "الهيستوجرام يتمدد إيجابياً." });
      if (h0 < h1 && h1 < h2 && h0 < 0) found.push({ name: "زخم MACD متسارع هبوطاً", dir: "SELL", pct: 66, desc: "الهيستوجرام يتمدد سلبياً." });
    }

    // 7) انضغاط بولينجر ثم كسر
    if (I.squeeze(b) && c[last] > b[last].upper) found.push({ name: "انفجار بولينجر صاعد (Squeeze)", dir: "BUY", pct: 74, desc: "انضغاط النطاق تلاه كسر علوي — حركة دافعة." });
    if (I.squeeze(b) && c[last] < b[last].lower) found.push({ name: "انفجار بولينجر هابط (Squeeze)", dir: "SELL", pct: 74, desc: "انضغاط النطاق تلاه كسر سفلي — حركة دافعة." });

    // 8) اختراق نطاق 30 شمعة
    if (c[last] > range30h) found.push({ name: "اختراق نطاق 30 شمعة", dir: "BUY", pct: 70, desc: "إغلاق فوق أعلى نطاق خلال 30 شمعة." });
    if (c[last] < range30l) found.push({ name: "اختراق نطاق 30 شمعة", dir: "SELL", pct: 70, desc: "إغلاق تحت أدنى نطاق خلال 30 شمعة." });

    // 9) استمرار الاتجاه
    if (uptrend && m.hist[last] > 0 && r[last] < 70) found.push({ name: "استمرار الاتجاه الصاعد", dir: "BUY", pct: 76, desc: "المتوسطات مصطفة صعوداً والزخم مؤكد وغير مشبع." });
    if (downtrend && m.hist[last] < 0 && r[last] > 30) found.push({ name: "استمرار الاتجاه الهابط", dir: "SELL", pct: 76, desc: "المتوسطات مصطفة هبوطاً والزخم مؤكد وغير مشبع." });

    // 10) انعكاس عند مستوى (شمعة مطرقة/شهاب عند دعم/مقاومة)
    const body = Math.abs(c[last] - cs[last].o), wickLow = Math.min(c[last], cs[last].o) - l[last], wickHigh = h[last] - Math.max(c[last], cs[last].o);
    const nearSupport = ind.sr && ind.sr.supports.some((s) => Math.abs(price - s) / price < 0.005);
    const nearResist = ind.sr && ind.sr.resistances.some((s) => Math.abs(price - s) / price < 0.005);
    if (nearSupport && wickLow > 2 * Math.max(body, price * 0.0005) && c[last] > cs[last].o) {
      found.push({ name: "انعكاس شرائي عند دعم (مطرقة)", dir: "BUY", pct: 73, desc: "شمعة مطرقة عند دعم قريب — رفض بيعي." });
    }
    if (nearResist && wickHigh > 2 * Math.max(body, price * 0.0005) && c[last] < cs[last].o) {
      found.push({ name: "انعكاس بيعي عند مقاومة (شهاب)", dir: "SELL", pct: 73, desc: "شمعة شهاب عند مقاومة قريبة — رفض شرائي." });
    }
    return found;
  }

  /* مرحلة السوق بأسلوب وايكوف مبسط */
  function wyckoffPhase(cs, ind) {
    const price = cs[cs.length - 1].c, e200 = ind.e200[cs.length - 1];
    const seg = (n) => {
      const a = cs.slice(-n * 2, -n), b = cs.slice(-n);
      const ra = Math.max(...a.map((x) => x.h)) - Math.min(...a.map((x) => x.l));
      const rb = Math.max(...b.map((x) => x.h)) - Math.min(...b.map((x) => x.l));
      return { ra, rb, va: a.reduce((s, x) => s + x.v, 0) / n, vb: b.reduce((s, x) => s + x.v, 0) / n };
    };
    const s = seg(30);
    const compressing = s.rb < s.ra * 0.8;
    if (price > e200 && compressing && s.vb > s.va) return "التوزيع — مراقبة انعكاس";
    if (price < e200 && compressing && s.vb > s.va) return "التجميع — مراقبة انطلاق";
    if (price > e200 && !compressing) return "المرحلة الصاعدة (Markup)";
    if (price < e200 && !compressing) return "المرحلة الهابطة (Markdown)";
    return "انتقالية";
  }

  /* مناطق العرض والطلب من أقوى 3 شموع */
  function supplyDemand(cs) {
    let bestUp = null, bestDown = null;
    for (let i = 3; i < cs.length; i++) {
      const move = Math.abs(cs[i].c - cs[i - 3].c);
      if (cs[i].c > cs[i - 3].c && (!bestUp || move > bestUp.move)) bestUp = { move, lo: Math.min(...cs.slice(i - 3, i).map((x) => x.l)), hi: Math.max(...cs.slice(i - 3, i).map((x) => x.h)), i };
      if (cs[i].c < cs[i - 3].c && (!bestDown || move > bestDown.move)) bestDown = { move, lo: Math.min(...cs.slice(i - 3, i).map((x) => x.l)), hi: Math.max(...cs.slice(i - 3, i).map((x) => x.h)), i };
    }
    const demand = bestUp ? { from: bestUp.lo, to: bestUp.hi, recent: cs.length - 1 - bestUp.i < 20 } : null;
    const supply = bestDown ? { from: bestDown.lo, to: bestDown.hi, recent: cs.length - 1 - bestDown.i < 20 } : null;
    return { demand, supply };
  }

  /* تحليل إطار واحد — يعيد كل شيء */
  function analyzeFrame(cs, opts = {}) {
    const c = cs.map((x) => x.c);
    const e20 = I.ema(c, 20), e50 = I.ema(c, 50), e200 = I.ema(c, 200);
    const r = I.rsi(c, 14), m = I.macd(c), b = I.boll(c), a = I.atr(cs), mf = I.mfi(cs), rocArr = I.roc(c, 12);
    const last = cs.length - 1, price = c[last];
    const sma50 = I.sma(c, 50);
    const avgVol = cs.slice(-21, -1).reduce((s, x) => s + x.v, 0) / 20;
    const volRatio = cs[last].v / Math.max(avgVol, 1);
    const sr = I.srLevels(cs, price);
    const hi100 = Math.max(...cs.slice(-100).map((x) => x.h)), lo100 = Math.min(...cs.slice(-100).map((x) => x.l));
    const fibo = I.fib(hi100, lo100);
    const sd = supplyDemand(cs);

    const trend = e20[last] > e50[last] && e50[last] > e200[last] ? "صاعد قوي"
      : e20[last] < e50[last] && e50[last] < e200[last] ? "هابط قوي"
      : e20[last] > e50[last] ? "صاعد" : "هابط";
    const up = trend.includes("صاعد"), down = trend.includes("هابط");

    // المسافة عن أقرب دعم/مقاومة (قاعدة منتصف النطاق)
    const s1 = sr.supports[0], r1 = sr.resistances[0];
    const distS = s1 ? (price - s1) / price : 1, distR = r1 ? (r1 - price) / price : 1;
    const atrPct = (a[last] || price * 0.005) / price;
    const midRange = s1 && r1 && distS > 2.2 * atrPct && distR > 2.2 * atrPct;

    const bullChecks = [
      { label: "السعر فوق EMA 20", ok: price > e20[last] },
      { label: "EMA 20 أعلى من EMA 50", ok: e20[last] > e50[last] },
      { label: "EMA 50 أعلى من EMA 200", ok: e50[last] > e200[last] },
      { label: "RSI ضمن منطقة غير متطرفة", ok: r[last] >= 35 && r[last] <= 68 },
      { label: "MACD فوق خط الإشارة", ok: m.hist[last] > 0 },
      { label: "حجم التداول أعلى من متوسطه", ok: volRatio > 1 },
      { label: "السعر ليس عند مقاومة قريبة", ok: !r1 || distR > 0.004 },
      { label: "ATR يسمح بهامش حركة معقول", ok: atrPct < 0.05 },
    ];
    const bearChecks = [
      { label: "السعر تحت EMA 20", ok: price < e20[last] },
      { label: "EMA 20 أدنى من EMA 50", ok: e20[last] < e50[last] },
      { label: "EMA 50 أدنى من EMA 200", ok: e50[last] < e200[last] },
      { label: "RSI ضمن منطقة غير متطرفة", ok: r[last] >= 32 && r[last] <= 65 },
      { label: "MACD تحت خط الإشارة", ok: m.hist[last] < 0 },
      { label: "حجم التداول أعلى من متوسطه", ok: volRatio > 1 },
      { label: "السعر ليس عند دعم قريب", ok: !s1 || distS > 0.004 },
      { label: "ATR يسمح بهامش حركة معقول", ok: atrPct < 0.05 },
    ];
    const bullScore = bullChecks.filter((x) => x.ok).length;
    const bearScore = bearChecks.filter((x) => x.ok).length;

    let direction = "WAIT", reason = "الشروط غير مكتملة؛ الأفضل انتظار وضوح الاتجاه.";

    if (r[last] > 70) { direction = "WAIT"; reason = "RSI فوق 70 — تشبع شرائي؛ تجنب مطاردة السعر."; }
    else if (r[last] < 30) { direction = "WAIT"; reason = "RSI تحت 30 — تشبع بيعي؛ انتظر استقرار الحركة."; }
    else if (midRange) { direction = "WAIT"; reason = "السعر في منتصف النطاق بين الدعم والمقاومة — لا يستحق الدخول هنا."; }
    else if (up && bullScore >= 6) { direction = "BUY"; reason = "ميل صاعد مع توافق عدة مؤشرات."; }
    else if (down && bearScore >= 6) { direction = "SELL"; reason = "ميل هابط مع توافق عدة مؤشرات."; }

    // قاعدة R:R — الهدف قريب والوقف بعيد مرفوض
    let plan = null, rr1 = 0;
    if (direction !== "WAIT") {
      plan = tradePlan({ price, sr, atr: a[last] }, direction);
      rr1 = plan.rr1;
      if (rr1 < 1.5) {
        direction = "WAIT";
        reason = "الهدف قريب والوقف بعيد (R:R أقل من 1.5) — صفقة 1:0.5 لا تستحق المخاطرة.";
        plan = null;
      }
    }

    // قائمة التحقق المعروضة تتبع الاتجاه، ثم يُضاف شرطا R:R والأخبار
    let checks = down && direction !== "BUY" ? bearChecks : bullChecks;
    checks = checks.concat([
      { label: "نسبة المخاطرة للعائد ≥ 1.5", ok: !!plan },
      { label: "لا يوجد خبر عالي الأثر قريب", ok: true, dyn: true },
    ]);
    let score = checks.filter((x) => x.ok).length;

    // الأخبار
    const news = newsProximity(new Date());
    checks[9] = { label: "لا يوجد خبر عالي الأثر قريب", ok: !news.near };
    if (news.near) score = checks.filter((x) => x.ok).length;
    if (news.near && direction !== "WAIT") {
      direction = "WAIT";
      reason = "لا تدخل قبل خبر عالي الأثر — حدث قريب: " + news.event.name + (news.inMinutes > 0 ? ` (بعد ${news.inMinutes} دقيقة)` : " (جارٍ الآن)");
      plan = null;
    }

    const playbooks = detectPlaybooks(cs, r, b, m, { e20, e50, sr });
    const chosen = playbooks.find((p) => p.dir === direction) || null;

    const baseScore = checks.filter((x) => x.ok).length;
    const grade = baseScore >= 8 && rr1 >= 2 ? "A" : baseScore >= 6 && rr1 >= 1.5 ? "B" : "C";
    const status = direction !== "WAIT"
      ? "الصفقة جاهزة — انتظر وصول السعر إلى منطقة الدخول المحددة"
      : "انتظر — الشروط غير مكتملة";

    return {
      price, rsi: r[last], e20: e20[last], e50: e50[last], e200: e200[last],
      sma50: sma50[last], trend, macd: m.hist[last], macdLine: m.line[last], macdSignal: m.signal[last],
      bb: b[last], atr: a[last], atrPct, mfi: mf[last], roc: rocArr[last], volRatio,
      checks, score: score, total: checks.length, direction, reason, status,
      grade, rr1, plan, playbook: chosen, playbooks,
      sr, fibo, fvg: I.fvg(cs), sd, wyckoff: wyckoffPhase(cs, { e200 }),
      news, newsEvents: upcomingNews(new Date()),
      hi100, lo100, closes: c, highs: cs.map((x) => x.h), lows: cs.map((x) => x.l),
    };
  }

  /* دمج عدة أطر زمنية (تأكيد) */
  function confluence(frames) {
    const keys = Object.keys(frames).filter((k) => frames[k]);
    const ups = keys.filter((k) => frames[k].trend.includes("صاعد")).length;
    const downs = keys.filter((k) => frames[k].trend.includes("هابط")).length;
    let bias = "متوازن";
    if (keys.length && ups === keys.length) bias = "صاعد على كل الأطر";
    else if (keys.length && downs === keys.length) bias = "هابط على كل الأطر";
    else if (ups > downs) bias = "صاعد غالباً";
    else if (downs > ups) bias = "هابط غالباً";
    return { bias, agree: (ups === keys.length || downs === keys.length) && keys.length > 0, ups, downs, total: keys.length };
  }

  return { analyzeFrame, confluence, upcomingNews, newsProximity, tradePlan, detectPlaybooks, decimals, roundTo };
});
