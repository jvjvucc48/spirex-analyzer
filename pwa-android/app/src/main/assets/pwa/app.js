/* SPIREX — التطبيق الرئيسي: ربط الواجهة بالمحرك والمصادر */
(function () {
  "use strict";
  const $ = (id) => document.getElementById(id);
  const S = window.SPXInd, E = window.SPXEngine, D = window.SPXData, C = window.SPXChart, V = window.SPXVision;

  /* ---------- أدوات عامة ---------- */
  const esc = (s) => String(s == null ? "" : s).replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]));
  const fmt = (n) => {
    n = +n; if (isNaN(n)) return "—";
    const d = n >= 1000 ? 1 : n >= 1 ? 4 : 6;
    return n.toLocaleString("en-US", { maximumFractionDigits: d });
  };
  const pct = (n) => `${n >= 0 ? "+" : ""}${Number(n).toFixed(2)}%`;
  function toast(msg) { const t = $("toast"); t.textContent = msg; t.classList.add("show"); setTimeout(() => t.classList.remove("show"), 2600); }
  const store = {
    get(k, def) { try { const v = JSON.parse(localStorage.getItem(k)); return v == null ? def : v; } catch (e) { return def; } },
    set(k, v) { try { localStorage.setItem(k, JSON.stringify(v)); } catch (e) {} },
    del(k) { try { localStorage.removeItem(k); } catch (e) {} },
  };

  /* ---------- الإعدادات ---------- */
  const DEFAULT_SETTINGS = { theme: "dark", sounds: true, notif: false, autoSpeak: false, autoAnalyze: true, alertThreshold: 1.5, riskPreset: "0.5", voice: "" };
  let settings = Object.assign({}, DEFAULT_SETTINGS, store.get("spirex_settings", {}));
  function saveSettings() { store.set("spirex_settings", settings); }
  function applySettings() {
    document.documentElement.setAttribute("data-theme", settings.theme);
    $("themeToggle").checked = settings.theme === "dark";
    $("soundsOn").checked = settings.sounds;
    $("notifOn").checked = settings.notif;
    $("autoSpeak").checked = settings.autoSpeak;
    $("autoAnalyze").checked = settings.autoAnalyze;
    $("alertThreshold").value = settings.alertThreshold;
    $("riskPreset").value = settings.riskPreset;
    $("calcRisk").value = settings.riskPreset;
    $("calcRiskNote").textContent = `مخاطرة افتراضية ${settings.riskPreset}%`;
  }

  /* ---------- الصوت والقراءة ---------- */
  let voices = [];
  function loadVoices() { voices = window.speechSynthesis ? speechSynthesis.getVoices() : []; fillVoiceSelect(); }
  if (window.speechSynthesis) { loadVoices(); speechSynthesis.onvoiceschanged = loadVoices; }
  function fillVoiceSelect() {
    const sel = $("voiceSelect");
    const ar = voices.filter((v) => v.lang && v.lang.toLowerCase().startsWith("ar"));
    const list = ar.length ? ar : voices;
    sel.innerHTML = list.map((v) => `<option value="${esc(v.name)}">${esc(v.name)} (${esc(v.lang || "?")})</option>`).join("") || '<option value="">صوت النظام</option>';
    if (settings.voice) { const o = [...sel.options].find((x) => x.value === settings.voice); if (o) sel.value = settings.voice; }
  }
  function speak(text) {
    if (!window.speechSynthesis) return toast("القراءة الصوتية غير مدعومة على هذا المتصفح");
    speechSynthesis.cancel();
    const u = new SpeechSynthesisUtterance(text);
    u.lang = "ar";
    const v = voices.find((x) => x.name === settings.voice);
    if (v) u.voice = v;
    u.rate = 0.95;
    speechSynthesis.speak(u);
  }
  function beep() {
    if (!settings.sounds) return;
    try {
      const ctx = new (window.AudioContext || window.webkitAudioContext)();
      const o = ctx.createOscillator(), g = ctx.createGain();
      o.connect(g); g.connect(ctx.destination);
      o.frequency.value = 880; g.gain.value = 0.08;
      o.start(); o.frequency.setValueAtTime(880, ctx.currentTime + 0.12);
      o.frequency.setValueAtTime(1170, ctx.currentTime + 0.24);
      o.stop(ctx.currentTime + 0.32);
    } catch (e) {}
  }
  function notify(title, body) {
    if (!settings.notif) return;
    try {
      if (Notification.permission === "granted") new Notification(title, { body, icon: "icons/icon.svg" });
    } catch (e) {}
  }

  /* ---------- الحالة ---------- */
  const state = { market: "crypto", symbol: "BTCUSDT", interval: "1h", candles: [], analysis: null, frames: {}, busy: false, lastCheck: null, counts: store.get("spirex_counts", { analyses: 0, alerts: 0 }) };

  /* ---------- التنقل ---------- */
  function switchTab(tab) {
    document.querySelectorAll(".tab").forEach((el) => { el.hidden = el.id !== "tab-" + tab; });
    document.querySelectorAll(".nav-btn").forEach((b) => b.classList.toggle("active", b.dataset.tab === tab));
    window.scrollTo({ top: 0 });
  }
  document.querySelectorAll(".nav-btn").forEach((b) => b.addEventListener("click", () => switchTab(b.dataset.tab)));
  $("goAnalysisBtn").onclick = () => switchTab("analysis");

  /* ---------- اختيار السوق والرمز ---------- */
  function fillSymbols() {
    const sel = $("symbolSelect");
    sel.innerHTML = D.CATALOG[state.market].map((x) => `<option value="${x.s}">${esc(x.n)} · ${esc(x.d)}</option>`).join("");
    sel.value = state.symbol;
  }
  function setMarket(m) {
    state.market = m;
    state.symbol = D.CATALOG[m][0].s;
    fillSymbols();
    document.querySelectorAll(".market-tab").forEach((b) => b.classList.toggle("active", b.dataset.market === m));
    analyze();
  }
  document.querySelectorAll(".market-tab").forEach((b) => b.addEventListener("click", () => setMarket(b.dataset.market)));

  /* ---------- التحليل متعدد الأطر ---------- */
  async function analyze() {
    if (state.busy) { toast("الوكيل مشغول الآن. حاول بعد لحظات."); return; }
    state.busy = true;
    const btn = $("analyzeBtn");
    btn.disabled = true; btn.textContent = "جارٍ التحليل...";
    $("agentStatus").textContent = "الوكيل يقرأ الشارت...";
    const market = state.market, symbol = state.symbol, interval = state.interval;
    try {
      const cs = await D.klines(market, symbol, interval);
      if (!cs || cs.length < 60) throw new Error("لا توجد بيانات لهذا الرمز");
      state.candles = cs;
      state.frames = {};
      state.frames[interval] = E.analyzeFrame(cs);
      const tfMap = { "15m": ["1h", "4h"], "1h": ["4h", "1d"], "4h": ["1d"], "1d": [] };
      const higher = tfMap[interval] || [];
      for (const tf of higher) {
        try {
          const c2 = await D.klines(market, symbol, tf);
          if (c2 && c2.length > 60) state.frames[tf] = E.analyzeFrame(c2);
        } catch (e) {}
      }
      const higherFrames = Object.fromEntries(higher.map((tf) => [tf, state.frames[tf]]).filter((x) => x[1]));
      const conf = E.confluence(higherFrames);
      let a = state.frames[interval];
      if (a.direction !== "WAIT" && Object.keys(higherFrames).length) {
        const wantUp = a.direction === "BUY";
        const agree = wantUp ? conf.ups >= conf.downs : conf.downs >= conf.ups;
        if (!agree) {
          a = Object.assign({}, a, { direction: "WAIT", plan: null, playbook: null, grade: "C", reason: "الإطار الأعلى يعارض الاتجاه — لا دخول بدون تأكيد من إطار أكبر.", status: "انتظر — الشروط غير مكتملة" });
        }
      }
      state.analysis = a;
      renderAnalysis(a, conf, market, symbol, interval);
      state.counts.analyses = (state.counts.analyses || 0) + 1;
      store.set("spirex_counts", state.counts);
      $("statAnalyses").textContent = state.counts.analyses;
      $("connectionState").textContent = "متصل بمصدر البيانات";
      $("agentStatus").textContent = "الوكيل يراقب";
      const now = new Date();
      $("lastReadTime").textContent = "الوكيل قرأ الشارت — " + now.toLocaleTimeString("ar-IQ");
      state.lastCheck = now;
      $("lastUpdated").textContent = "آخر تحديث: " + now.toLocaleTimeString("ar-IQ");
      saveHistory(market, symbol, a);
      if (settings.autoSpeak) speak(summaryText(a, market, symbol, interval));
    } catch (e) {
      $("connectionState").textContent = "تعذر الاتصال";
      $("agentStatus").textContent = "انتهت الجلسة — أعد المحاولة";
      toast("فشل الاتصال — أعد المحاولة" + (e.message ? " · " + e.message : ""));
    } finally {
      state.busy = false; btn.disabled = false; btn.innerHTML = 'حلّل الآن <span>✦</span>';
    }
  }

  function summaryText(a, market, symbol, interval) {
    const name = (D.CATALOG[market] || []).find((x) => x.s === symbol);
    let t = `تحليل ${name ? name.n : symbol} على إطار ${interval}. الاتجاه ${a.trend}. التوصية ${a.direction}. ${a.reason} `;
    if (a.plan) t += `منطقة الدخول ${fmt(a.plan.entry)}، وقف الخسارة ${fmt(a.plan.stop)}، الهدف الأول ${fmt(a.plan.t1)}، بنسبة مخاطرة إلى عائد ${a.plan.rr1.toFixed(1)}. `;
    t += `التصنيف ${a.grade}. `;
    if (a.news.near) t += `تنبيه: خبر عالي الأثر قريب — ${a.news.event.name}. `;
    t += "هذا تحليل تعليمي وليس توصية مالية.";
    return t;
  }

  /* ---------- العرض ---------- */
  function renderAnalysis(a, conf, market, symbol, interval) {
    const name = (D.CATALOG[market] || []).find((x) => x.s === symbol);
    $("assetName").textContent = name ? name.n : symbol;
    $("assetSymbol").textContent = name ? name.d : symbol;
    $("assetPrice").textContent = fmt(a.price);
    const base = a.closes.length > 25 ? a.closes[a.closes.length - 26] : a.closes[0];
    $("assetChange").textContent = pct((a.price - base) / base * 100) + " (آخر 25 شمعة)";
    $("assetChange").style.color = a.price >= base ? "var(--green)" : "var(--red-alt)";
    $("chartStatus").textContent = `${state.candles.length} شمعة · ${interval} · ${D.MARKETS[market].label}`;

    // الشارت
    const ema20 = S.ema(a.closes, 20);
    const fvgZones = [
      ...a.fvg.bull.slice(-2).map((z) => ({ dir: "bull", from: z.from, top: z.top, bottom: z.bottom })),
      ...a.fvg.bear.slice(-2).map((z) => ({ dir: "bear", from: z.from, top: z.top, bottom: z.bottom })),
    ];
    C.draw($("priceChart"), state.candles, {
      ema20,
      supports: a.sr.supports.slice(0, 2),
      resistances: a.sr.resistances.slice(0, 2),
      fib: a.fibo,
      fvgZones,
    });

    // الإشارة
    const sc = $("signalCard");
    sc.classList.remove("sell", "wait");
    sc.classList.add(a.direction === "SELL" ? "sell" : a.direction === "WAIT" ? "wait" : "");
    $("signalText").textContent = a.direction;
    $("signalText").style.color = a.direction === "BUY" ? "var(--green)" : a.direction === "SELL" ? "var(--red-alt)" : "var(--gold-bright)";
    $("signalReason").textContent = a.reason;
    $("signalStatus").textContent = a.status;
    $("gradeBadge").textContent = a.grade === "A" ? "التصنيف A — إعداد قوي" : a.grade === "B" ? "التصنيف B — إعداد متوسط" : "التصنيف C — انتظار";
    $("signalPrice").textContent = fmt(a.price);
    $("signalRsi").textContent = a.rsi.toFixed(1);
    $("signalTrend").textContent = a.trend;
    $("signalScore").textContent = `${a.score}/${a.total}`;

    // التأكيد متعدد الأطر
    const confRow = $("confluenceRow");
    confRow.hidden = false;
    const b = $("confluenceBadge");
    b.textContent = conf.total ? `${conf.ups}↑ ${conf.downs}↓` : "إطار واحد";
    b.className = "confluence-badge " + (conf.agree ? "agree" : conf.total ? "clash" : "");
    $("confluenceText").textContent = `الأطر الأعلى: ${conf.bias}` + (conf.agree ? " — تأكيد كامل ✓" : conf.total ? " — بلا تأكيد كامل" : "");

    // خطة الصفقة
    const pc = $("planCard");
    if (a.plan) {
      pc.hidden = false;
      $("planEntry").textContent = fmt(a.plan.entry);
      $("planStop").textContent = fmt(a.plan.stop);
      $("planT1").textContent = fmt(a.plan.t1);
      $("planT2").textContent = fmt(a.plan.t2);
      $("planRR").textContent = `R:R ${a.plan.rr1.toFixed(1)} / ${a.plan.rr2.toFixed(1)}`;
      $("planPlaybook").innerHTML = `<b>الـ Playbook:</b> ${a.playbook ? esc(a.playbook.name + " — " + a.playbook.desc) : "لا يوجد نمط محدد — اعتماد على توافق المؤشرات"} ` + (a.playbooks.length > 1 ? `<small>(وجد المحرك ${a.playbooks.length} أنماط مرشحة)</small>` : "");
      $("planWyckoff").innerHTML = `<b>مرحلة السوق:</b> ${esc(a.wyckoff)}`;
      const sd = [];
      if (a.sd.demand) sd.push("منطقة طلب قريبة: " + fmt(a.sd.demand.from) + " – " + fmt(a.sd.demand.to));
      if (a.sd.supply) sd.push("منطقة عرض قريبة: " + fmt(a.sd.supply.from) + " – " + fmt(a.sd.supply.to));
      $("planSD").innerHTML = `<b>عرض/طلب:</b> ${sd.length ? sd.join(" · ") : "لا مناطق واضحة قريبة"}`;
    } else pc.hidden = true;

    const nw = $("planNews");
    if (a.news.near) {
      nw.hidden = false;
      $("planNewsText").textContent = `لا تدخل قبل خبر عالي الأثر — ${a.news.event.name} ${a.news.inMinutes >= 0 ? `(بعد ${a.news.inMinutes} دقيقة)` : "(جارٍ الآن)"}`;
    } else nw.hidden = true;

    renderIndicators(a);
    renderChecks(a);
  }

  function renderIndicators(a) {
    const rows = [
      ["RSI (14)", fmt(a.rsi), a.rsi > 70 ? "تشبع شرائي" : a.rsi < 30 ? "تشبع بيعي" : "متوازن"],
      ["EMA 20", fmt(a.e20), a.price > a.e20 ? "السعر أعلى" : "السعر أدنى"],
      ["EMA 50", fmt(a.e50), ""],
      ["EMA 200", fmt(a.e200), ""],
      ["SMA 50", fmt(a.sma50), ""],
      ["MACD Histogram", fmt(a.macd), a.macd > 0 ? "إيجابي" : "سلبي"],
      ["MACD Signal", fmt(a.macdSignal), ""],
      ["Bollinger Upper", fmt(a.bb && a.bb.upper), ""],
      ["Bollinger Lower", fmt(a.bb && a.bb.lower), ""],
      ["ATR (14)", fmt(a.atr), `${(a.atrPct * 100).toFixed(2)}% من السعر`],
      ["MFI (14)", fmt(a.mfi), ""],
      ["ROC (12)", a.roc == null ? "—" : fmt(a.roc) + "%", ""],
      ["Volume / Avg", a.volRatio.toFixed(2) + "x", ""],
      ["دعم أقرب", fmt(a.sr.supports[0]), ""],
      ["مقاومة أقرب", fmt(a.sr.resistances[0]), ""],
    ];
    $("indicatorList").innerHTML = rows.map((x) => `<div class="indicator-row"><span>${x[0]} ${x[2] ? `<small style="color:var(--muted)">· ${esc(x[2])}</small>` : ""}</span><b>${x[1]}</b></div>`).join("");
  }

  function renderChecks(a) {
    $("checkList").innerHTML = a.checks.map((x) => `<div class="check-row"><span>${esc(x.label)}</span><b class="check-mark ${x.ok ? "ok" : ""}">${x.ok ? "✓" : "—"}</b></div>`).join("");
    $("checkCount").textContent = `${a.score} / ${a.total}`;
  }

  /* ---------- السجل ---------- */
  function saveHistory(market, symbol, a) {
    let h = store.get("spirex_history", []);
    const name = (D.CATALOG[market] || []).find((x) => x.s === symbol);
    h.unshift({ symbol: name ? name.d : symbol, market, direction: a.direction, grade: a.grade, score: a.score, total: a.total, time: new Date().toLocaleString("ar-IQ") });
    store.set("spirex_history", h.slice(0, 20));
    renderHistory();
  }
  function renderHistory() {
    const h = store.get("spirex_history", []);
    $("historyList").innerHTML = h.length ? h.map((x) => `<div class="history-item"><b>${esc(x.symbol)} · ${esc(x.direction)}</b><small>${x.grade} · ${x.score}/${x.total} · ${esc(x.time)}</small></div>`).join("") : '<span class="empty-state">لا يوجد سجل بعد</span>';
  }
  $("clearHistoryBtn").onclick = () => { store.del("spirex_history"); renderHistory(); toast("تم مسح السجل المحلي"); };

  /* ---------- قائمة المراقبة والتنبيهات ---------- */
  function watchList() { return store.get("spirex_watch", []); }
  function renderWatch() {
    const w = watchList();
    $("watchCount").textContent = `${w.length} ${w.length === 1 ? "أصل" : "أصول"}`;
    $("watchList").innerHTML = w.length ? w.map((x) => `<div class="watch-item"><b>${esc(x.name)}</b><span style="color:var(--muted)">${esc(x.symbol)}</span><span style="font-family:'Chakra Petch'">${x.lastPrice ? fmt(x.lastPrice) : "—"}</span><button data-remove="${esc(x.key)}">حذف</button></div>`).join("") : '<span class="empty-state">لا توجد أصول محفوظة بعد — أضفها من صفحة التحليل</span>';
  }
  $("watchList").addEventListener("click", (e) => {
    const k = e.target.dataset.remove;
    if (k) { store.set("spirex_watch", watchList().filter((x) => x.key !== k)); renderWatch(); }
  });
  $("addWatchBtn").onclick = () => {
    const w = watchList();
    const name = (D.CATALOG[state.market] || []).find((x) => x.s === state.symbol);
    const key = state.market + ":" + state.symbol;
    if (w.some((x) => x.key === key)) return toast("الأصل موجود بالفعل في المراقبة");
    w.push({ key, market: state.market, symbol: state.symbol, name: name ? name.n : state.symbol, lastPrice: state.analysis ? state.analysis.price : null });
    store.set("spirex_watch", w);
    renderWatch();
    toast("أصبح الوكيل يراقب " + (name ? name.n : state.symbol) + " — فحص كل 5 دقائق");
  };
  function renderAlerts() {
    const al = store.get("spirex_alerts", []);
    $("homeAlertsList").innerHTML = al.length ? al.map((x) => `<div class="alert-item">${esc(x.text)}<small>${esc(x.time)}</small></div>`).join("") : '<span class="empty-state">لا توجد تنبيهات بعد</span>';
    $("statAlerts").textContent = state.counts.alerts || 0;
  }
  function addAlert(text) {
    const al = store.get("spirex_alerts", []);
    al.unshift({ text, time: new Date().toLocaleTimeString("ar-IQ") });
    store.set("spirex_alerts", al.slice(0, 15));
    state.counts.alerts = (state.counts.alerts || 0) + 1;
    store.set("spirex_counts", state.counts);
    renderAlerts();
  }
  async function checkWatch() {
    const w = watchList();
    if (!w.length) return;
    // أسعار حالية لكل سوق
    const prices = {};
    try {
      const cryptos = w.filter((x) => x.market === "crypto");
      if (cryptos.length) {
        const all = await D.binanceTickers();
        cryptos.forEach((x) => { const t = all.find((z) => z.symbol === x.symbol); if (t) prices[x.key] = +t.lastPrice; });
      }
      for (const x of w.filter((z) => z.market === "gold")) { try { prices[x.key] = (await D.goldPrice()).price; } catch (e) {} }
      const y = w.filter((z) => z.market === "forex" || z.market === "index");
      if (y.length) {
        const q = await D.yahooQuotes(y.map((x) => x.symbol));
        y.forEach((x) => { if (q[x.symbol]) prices[x.key] = q[x.symbol].price; });
      }
    } catch (e) { return; }
    // مقارنة
    const th = +settings.alertThreshold || 1.5;
    const updated = w.map((x) => {
      const p = prices[x.key];
      if (p != null && x.lastPrice != null) {
        const chg = ((p - x.lastPrice) / x.lastPrice) * 100;
        if (Math.abs(chg) >= th) {
          addAlert(`${x.name} تحرك ${chg >= 0 ? "صعوداً" : "هبوطاً"} بنسبة ${Math.abs(chg).toFixed(2)}% — من ${fmt(x.lastPrice)} إلى ${fmt(p)}`);
          toast(`⚠ تنبيه: ${x.name} ${pct(chg)}`);
          beep();
          notify("SPIREX — تنبيه مراقبة", `${x.name} تحرك بنسبة ${pct(chg)} (${fmt(p)})`);
        }
      }
      return Object.assign({}, x, { lastPrice: p != null ? p : x.lastPrice });
    });
    store.set("spirex_watch", updated);
    renderWatch();
    $("lastReadTime").textContent = "فحص المراقبة — " + new Date().toLocaleTimeString("ar-IQ");
  }

  /* ---------- الشريط الرئيسي ---------- */
  async function loadTicker() {
    try {
      const all = await D.binanceTickers();
      for (const s of ["BTCUSDT", "ETHUSDT"]) {
        const x = all.find((z) => z.symbol === s);
        if (x) {
          $(s === "BTCUSDT" ? "btcPrice" : "ethPrice").textContent = fmt(+x.lastPrice);
          const el = $(s === "BTCUSDT" ? "btcChange" : "ethChange");
          el.textContent = pct(+x.priceChangePercent);
          el.style.color = +x.priceChangePercent >= 0 ? "var(--green)" : "var(--red-alt)";
        }
      }
      $("connectionState").textContent = "متصل بمصدر البيانات";
    } catch (e) { $("connectionState").textContent = "مصدر البيانات غير متاح"; }
  }
  async function loadGold() {
    try {
      const g = await D.goldPrice();
      $("goldPrice").textContent = fmt(g.price);
      $("marketGoldPrice").textContent = fmt(g.price);
      $("marketGoldTime").textContent = "آخر تحديث " + new Date(g.updatedAt).toLocaleTimeString("ar-IQ");
      try {
        const cs = await D.yahooKlines("GC=F", "1d");
        const chg = ((cs[cs.length - 1].c - cs[cs.length - 2].c) / cs[cs.length - 2].c) * 100;
        $("goldChange").textContent = pct(chg) + " (24h)";
        $("goldChange").style.color = chg >= 0 ? "var(--green)" : "var(--red-alt)";
      } catch (e) { $("goldChange").textContent = "spot لحظي"; }
    } catch (e) { $("goldPrice").textContent = "—"; }
  }
  async function loadFear() {
    try {
      const d = await D.fearGreed();
      $("fearValue").textContent = d.value;
      $("fearLabel").textContent = d.label;
      const bar = $("fearBar");
      bar.style.setProperty("--f", Math.min(97, Math.max(3, d.value)) + "%");
    } catch (e) { $("fearValue").textContent = "—"; }
  }

  /* ---------- تبويب السوق ---------- */
  async function loadTop() {
    $("topTable").innerHTML = '<tr><td colspan="4" class="empty-state">جارٍ التحميل...</td></tr>';
    try {
      const d = await D.coingeckoMarkets(12);
      $("topTable").innerHTML = d.map((x) => `<tr>
        <td><div class="coin-cell"><img src="${esc(x.image)}" alt=""><b>${esc(x.name)}</b><small style="color:var(--muted)">${esc(x.symbol.toUpperCase())}</small></div></td>
        <td style="font-family:'Chakra Petch';direction:ltr;text-align:right">${fmt(x.current_price)}</td>
        <td style="color:${x.price_change_percentage_24h >= 0 ? "var(--green)" : "var(--red-alt)"};font-family:'Chakra Petch'">${pct(x.price_change_percentage_24h)}</td>
        <td style="font-family:'Chakra Petch';direction:ltr;text-align:right">${x.market_cap >= 1e12 ? (x.market_cap / 1e12).toFixed(2) + "T" : x.market_cap >= 1e9 ? (x.market_cap / 1e9).toFixed(1) + "B" : (x.market_cap / 1e6).toFixed(0) + "M"}</td>
      </tr>`).join("");
    } catch (e) { $("topTable").innerHTML = '<tr><td colspan="4" class="empty-state">تعذر تحميل القائمة</td></tr>'; }
  }
  async function loadTrending() {
    try {
      const d = await D.coingeckoTrending();
      const html = d.map((x) => `<div class="trend-item"><img src="${esc(x.img)}" alt=""><b>${esc(x.name)}</b><small>#${x.rank || "—"}</small></div>`).join("");
      $("trendingList").innerHTML = html || '<span class="empty-state">لا بيانات</span>';
      $("newsTrending").innerHTML = html || '<span class="empty-state">لا بيانات</span>';
    } catch (e) {
      $("trendingList").innerHTML = '<span class="empty-state">تعذر التحميل</span>';
      $("newsTrending").innerHTML = '<span class="empty-state">تعذر التحميل</span>';
    }
  }
  async function loadQuotes() {
    $("quotesTable").innerHTML = '<tr><td colspan="3" class="empty-state">جارٍ التحميل...</td></tr>';
    try {
      const syms = [...D.CATALOG.forex, ...D.CATALOG.index];
      const q = await D.yahooQuotes(syms.map((x) => x.s));
      const rows = [];
      for (const s of syms) {
        const v = q[s.s];
        if (!v) continue;
        const chg = v.prevClose ? ((v.price - v.prevClose) / v.prevClose) * 100 : null;
        rows.push(`<tr><td><b>${esc(s.n)}</b> <small style="color:var(--muted)">${esc(s.d)}</small></td>
          <td style="font-family:'Chakra Petch';direction:ltr;text-align:right">${fmt(v.price)}</td>
          <td style="color:${chg == null ? "var(--muted)" : chg >= 0 ? "var(--green)" : "var(--red-alt)"};font-family:'Chakra Petch'">${chg == null ? "—" : pct(chg)}</td></tr>`);
      }
      $("quotesTable").innerHTML = rows.join("") || '<tr><td colspan="3" class="empty-state">لا بيانات</td></tr>';
    } catch (e) { $("quotesTable").innerHTML = '<tr><td colspan="3" class="empty-state">تعذر التحميل</td></tr>'; }
  }

  /* ---------- الأخبار ---------- */
  function renderNews() {
    const evs = E.upcomingNews(new Date());
    const now = new Date();
    const html = evs.slice(0, 8).map((ev) => {
      const diff = ev.time - now;
      let when;
      if (diff < 0) when = "انتهى";
      else if (diff < 3600e3) when = "بعد " + Math.max(1, Math.round(diff / 60000)) + " دقيقة";
      else if (diff < 24 * 3600e3) when = "بعد " + Math.round(diff / 3600e3) + " ساعة";
      else when = "بعد " + Math.round(diff / 86400e3) + " يوم";
      const near = diff > -3600e3 && diff < 3 * 3600e3;
      const impact = ev.impact >= 3 ? '<span class="impact high">أثر عالي</span>' : '<span class="impact mid">أثر متوسط</span>';
      return `<div class="news-item ${near ? "near" : ""}"><span>${esc(ev.name)}</span>${impact}<span class="when">${ev.time.toLocaleString("ar-IQ", { day: "numeric", month: "short", hour: "2-digit", minute: "2-digit" })} · ${when}</span></div>`;
    }).join("");
    $("newsEvents").innerHTML = html;
  }

  /* ---------- حاسبة حجم المركز ---------- */
  $("calcBtn").onclick = () => {
    const bal = +$("calcBalance").value, risk = +$("calcRisk").value, entry = +$("calcEntry").value, stop = +$("calcStop").value, target = +$("calcTarget").value;
    const res = $("calcResult");
    if (!bal || !risk || !entry || !stop || entry === stop) {
      res.hidden = false;
      res.innerHTML = '<span class="warn">أدخل رأس المال ونسبة المخاطرة وسعري الدخول والوقف (يجب أن يختلفا).</span>';
      return;
    }
    const perUnit = Math.abs(entry - stop);
    const riskAmount = bal * risk / 100;
    const units = riskAmount / perUnit;
    const notional = units * entry;
    let out = `<b>حجم المركز: ${units >= 100 ? Math.round(units).toLocaleString("en-US") : units.toFixed(4)} وحدة</b><br>`;
    out += `المبلغ المخاطَر عند الوقف: ${fmt(riskAmount)} $ (${risk}% من رأس المال)<br>`;
    out += `القيمة الاسمية للمركز: ${fmt(notional)} $<br>`;
    if (target) {
      const rr = Math.abs(target - entry) / perUnit;
      out += `نسبة المخاطرة إلى العائد المتوقعة: <b>${rr.toFixed(2)} : 1</b>${rr < 1.5 ? ' <span class="warn">⚠ أقل من 1.5 — لا يستحق الدخول</span>' : ""}<br>`;
    }
    if (risk > 1) out += `<span class="warn">⚠ مخاطرة أعلى من 1%: توصية الخبراء ألا تتجاوز 0.5% لكل صفقة.</span>`;
    res.hidden = false;
    res.innerHTML = out;
  };

  /* ---------- دفتر الصفقات ---------- */
  function journal() { return store.get("spirex_journal", []); }
  function addJournal(symbol, dir, result, note) {
    if (!symbol) return toast("اكتب اسم الأصل أولاً");
    const j = journal();
    j.unshift({ symbol, dir, result, note, time: new Date().toLocaleString("ar-IQ") });
    store.set("spirex_journal", j.slice(0, 100));
    renderJournal();
  }
  function renderJournal() {
    const j = journal();
    const wins = j.filter((x) => x.result === "win").length;
    const losses = j.filter((x) => x.result === "loss").length;
    const total = j.length;
    const winrate = total ? Math.round(wins / total * 100) : 0;
    let streak = 0, best = 0;
    for (const x of j) { if (x.result === "win") { streak++; best = Math.max(best, streak); } else if (x.result === "loss") streak = 0; }
    $("journalStats").innerHTML = `<span>الكل: <b>${total}</b></span><span>ربح: <b>${wins}</b></span><span>خسارة: <b>${losses}</b></span><span>نسبة النجاح: <b>${winrate}%</b></span><span>السلسلة الحالية: <b>🔥 ${streak}</b></span><span>أفضل سلسلة: <b>${best}</b></span>`;
    $("statStreak").textContent = streak;
    $("statWinrate").textContent = total ? winrate + "%" : "—";
    $("streakBadge").textContent = "🔥 " + streak;
    $("journalList").innerHTML = j.length ? j.map((x) => `<div class="history-item"><b style="color:${x.result === "win" ? "var(--green)" : "var(--red-alt)"}">${esc(x.symbol)} · ${x.dir === "BUY" ? "شراء" : "بيع"} · ${x.result === "win" ? "✔" : "✘"}</b><small>${esc(x.note || "")} · ${esc(x.time)}</small></div>`).join("") : '<span class="empty-state">لا توجد صفقات مسجلة بعد</span>';
  }
  $("journalAddBtn").onclick = () => addJournal($("journalSymbol").value.trim().toUpperCase(), $("journalDir").value, $("journalResult").value, $("journalNote").value.trim());
  $("journalClearBtn").onclick = () => { store.del("spirex_journal"); renderJournal(); toast("تم مسح الدفتر"); };
  $("winBtn").onclick = () => { const nm = (D.CATALOG[state.market] || []).find((x) => x.s === state.symbol); addJournal(nm ? nm.d : state.symbol, state.analysis ? state.analysis.direction : "BUY", "win", "من التحليل"); toast("سُجّلت الصفقة رابحة 🔥"); };
  $("lossBtn").onclick = () => { const nm = (D.CATALOG[state.market] || []).find((x) => x.s === state.symbol); addJournal(nm ? nm.d : state.symbol, state.analysis ? state.analysis.direction : "BUY", "loss", "من التحليل"); toast("سُجّلت الصفقة خاسرة — لا تطارد الخسارة"); };

  /* ---------- الرؤية (تحليل صورة) ---------- */
  $("visionInput").addEventListener("change", async (e) => {
    const file = e.target.files && e.target.files[0];
    if (!file) return;
    const res = $("visionResult");
    res.hidden = false;
    res.innerHTML = "الوكيل يقرأ الصورة...";
    try {
      const { img, url } = await V.loadImage(file);
      const r = V.analyze(img);
      URL.revokeObjectURL(url);
      res.innerHTML = V.summary(r).map((l) => `<div>${esc(l)}</div>`).join("");
      toast("انتهى تحليل الصورة");
    } catch (err) {
      res.innerHTML = '<span style="color:var(--red-alt)">تعذر تحليل الصورة — جرّب صورة أوضح.</span>';
    }
    e.target.value = "";
  });

  /* ---------- نسخ ومشاركة ---------- */
  function analysisText() {
    const a = state.analysis;
    if (!a) return "لا يوجد تحليل بعد.";
    const nm = (D.CATALOG[state.market] || []).find((x) => x.s === state.symbol);
    let t = `SPIREX — تحليل ${nm ? nm.n : state.symbol} (${state.interval})\n`;
    t += `السعر: ${fmt(a.price)}\nالاتجاه: ${a.trend} · RSI ${a.rsi.toFixed(1)}\n`;
    t += `التوصية: ${a.direction} · التصنيف ${a.grade} · النتيجة ${a.score}/${a.total}\n${a.reason}\n`;
    if (a.plan) t += `الدخول: ${fmt(a.plan.entry)} | الوقف: ${fmt(a.plan.stop)} | T1: ${fmt(a.plan.t1)} | T2: ${fmt(a.plan.t2)} | R:R ${a.plan.rr1.toFixed(1)}\n`;
    if (a.playbook) t += `النمط: ${a.playbook.name}\n`;
    t += "تعليمي فقط — ليس توصية مالية.";
    return t;
  }
  $("copyBtn").onclick = async () => {
    const t = analysisText();
    try { await navigator.clipboard.writeText(t); toast("نُسخ التحليل إلى الحافظة"); }
    catch (e) {
      const ta = document.createElement("textarea"); ta.value = t; document.body.appendChild(ta);
      ta.select(); document.execCommand("copy"); ta.remove(); toast("نُسخ التحليل إلى الحافظة");
    }
  };
  $("shareBtn").onclick = async () => {
    const t = analysisText();
    if (navigator.share) { try { await navigator.share({ title: "SPIREX تحليل", text: t }); return; } catch (e) {} }
    $("copyBtn").click();
  };
  $("listenBtn").onclick = () => {
    if (!state.analysis) return toast("حلّل أولاً ثم استمع");
    speak(summaryText(state.analysis, state.market, state.symbol, state.interval));
  };

  /* ---------- الإعدادات ---------- */
  $("themeToggle").onchange = (e) => { settings.theme = e.target.checked ? "dark" : "light"; saveSettings(); applySettings(); };
  $("soundsOn").onchange = (e) => { settings.sounds = e.target.checked; saveSettings(); if (settings.sounds) beep(); };
  $("notifOn").onchange = async (e) => {
    if (e.target.checked) {
      if (!("Notification" in window)) { toast("المتصفح لا يدعم الإشعارات"); e.target.checked = false; return; }
      const p = await Notification.requestPermission();
      if (p !== "granted") { toast("لم تُمنح صلاحية الإشعارات"); e.target.checked = false; }
    }
    settings.notif = e.target.checked; saveSettings();
  };
  $("autoSpeak").onchange = (e) => { settings.autoSpeak = e.target.checked; saveSettings(); };
  $("autoAnalyze").onchange = (e) => { settings.autoAnalyze = e.target.checked; saveSettings(); };
  $("alertThreshold").onchange = (e) => { settings.alertThreshold = Math.min(20, Math.max(0.2, +e.target.value || 1.5)); saveSettings(); applySettings(); };
  $("riskPreset").onchange = (e) => { settings.riskPreset = e.target.value; saveSettings(); applySettings(); };
  $("voiceSelect").onchange = (e) => { settings.voice = e.target.value; saveSettings(); };
  $("voiceTestBtn").onclick = () => speak("مرحباً، هذه تجربة لصوت القراءة في سبايركس.");
  $("resetBtn").onclick = () => {
    if (!confirm("سيتم حذف كل البيانات المحلية: السجل، المراقبة، الدفتر والإعدادات. متابعة؟")) return;
    ["spirex_history", "spirex_watch", "spirex_journal", "spirex_alerts", "spirex_counts", "spirex_settings"].forEach((k) => store.del(k));
    location.reload();
  };
  $("exportBtn").onclick = () => {
    const data = {
      history: store.get("spirex_history", []), watch: store.get("spirex_watch", []),
      journal: store.get("spirex_journal", []), alerts: store.get("spirex_alerts", []),
      counts: store.get("spirex_counts", {}), settings,
    };
    const content = JSON.stringify(data, null, 2);
    const filename = "spirex-backup-" + new Date().toISOString().slice(0, 10) + ".json";
    if (window.SpirexAndroid && typeof window.SpirexAndroid.saveBackup === "function") {
      window.SpirexAndroid.saveBackup(filename, content);
      return;
    }
    const blob = new Blob([content], { type: "application/json" });
    const a = document.createElement("a");
    a.href = URL.createObjectURL(blob);
    a.download = filename;
    a.click(); URL.revokeObjectURL(a.href);
  };
  $("importInput").addEventListener("change", (e) => {
    const file = e.target.files && e.target.files[0];
    if (!file) return;
    const reader = new FileReader();
    reader.onload = () => {
      try {
        const d = JSON.parse(reader.result);
        Object.keys(d).forEach((k) => {
          if (k === "settings") store.set("spirex_settings", Object.assign({}, DEFAULT_SETTINGS, d.settings));
          else store.set("spirex_" + k, d[k]);
        });
        toast("تم استيراد النسخة"); location.reload();
      } catch (err) { toast("ملف غير صالح"); }
    };
    reader.readAsText(file);
  });

  /* ---------- أزرار عامة ---------- */
  $("analyzeBtn").onclick = analyze;
  $("refreshBtn").onclick = () => { loadTicker(); loadFear(); loadGold(); analyze(); };
  $("loadTopBtn").onclick = loadTop;
  $("loadTrendingBtn").onclick = loadTrending;
  $("loadQuotesBtn").onclick = loadQuotes;
  $("loadGoldBtn").onclick = loadGold;
  $("symbolSelect").onchange = (e) => { state.symbol = e.target.value; analyze(); };
  $("intervalSelect").onchange = (e) => { state.interval = e.target.value; analyze(); };
  window.addEventListener("resize", () => { if (state.candles.length && state.analysis) C.draw($("priceChart"), state.candles, { ema20: S.ema(state.analysis.closes, 20), supports: state.analysis.sr.supports.slice(0, 2), resistances: state.analysis.sr.resistances.slice(0, 2), fib: state.analysis.fibo, fvgZones: [] }); });

  /* ---------- العد التنازلي والفحوص الدورية ---------- */
  function tickCountdown() {
    if (!state.lastCheck) { $("watchCountDown").textContent = "فحص كل 5 دقائق"; return; }
    const left = Math.max(0, 300000 - (Date.now() - state.lastCheck.getTime()));
    if (left <= 0) return;
    const m = Math.floor(left / 60000), s = Math.floor((left % 60000) / 1000);
    $("watchCountDown").textContent = `الفحص التالي بعد ${m}:${String(s).padStart(2, "0")}`;
  }

  /* ---------- التشغيل ---------- */
  function init() {
    applySettings();
    fillSymbols();
    renderHistory(); renderWatch(); renderAlerts(); renderJournal(); renderNews();
    $("statAnalyses").textContent = state.counts.analyses || 0;
    $("statAlerts").textContent = state.counts.alerts || 0;
    $("agentStatus").textContent = "الوكيل يقرأ الأسواق...";
    loadTicker(); loadGold(); loadFear();
    loadTop(); loadTrending(); loadQuotes();
    analyze();
    setInterval(loadTicker, 60000);
    setInterval(loadFear, 300000);
    setInterval(checkWatch, 300000);
    setInterval(tickCountdown, 1000);
    setInterval(() => { if (settings.autoAnalyze && !document.hidden) analyze(); }, 300000);
    checkWatch();
    if ("serviceWorker" in navigator && location.protocol.startsWith("http")) {
      navigator.serviceWorker.register("./sw.js").catch(() => {});
    }
  }
  init();
})();
