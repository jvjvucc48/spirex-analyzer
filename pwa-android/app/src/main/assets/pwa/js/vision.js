/* SPIREX Vision — تحليل محلي لصورة شارت (بدون خوادم، تعليمي) */
(function (global, factory) {
  const mod = factory();
  if (typeof module !== "undefined" && module.exports) module.exports = mod;
  else global.SPXVision = mod;
})(typeof globalThis !== "undefined" ? globalThis : typeof self !== "undefined" ? self : typeof window !== "undefined" ? window : this, function () {
  "use strict";

  function loadImage(file) {
    return new Promise((res, rej) => {
      const url = URL.createObjectURL(file);
      const img = new Image();
      img.onload = () => res({ img, url });
      img.onerror = () => rej(new Error("تعذر قراءة الصورة"));
      img.src = url;
    });
  }

  /* تحليل الصورة: اتجاه عام، معنويات الألوان، مستويات أفقية تقريبية */
  function analyze(img) {
    const W = 160, H = 120;
    const cv = document.createElement("canvas");
    cv.width = W; cv.height = H;
    const ctx = cv.getContext("2d");
    ctx.drawImage(img, 0, 0, W, H);
    const px = ctx.getImageData(0, 0, W, H).data;

    const lum = (i) => 0.2126 * px[i] + 0.7152 * px[i + 1] + 0.0722 * px[i + 2];
    const isGreen = (i) => px[i + 1] > px[i] * 1.25 && px[i + 1] > px[i + 2] * 1.25 && px[i + 1] > 60;
    const isRed = (i) => px[i] > px[i + 1] * 1.25 && px[i] > px[i + 2] * 1.25 && px[i] > 60;

    // انحدار اتجاه السطوع من اليسار لليمين (متوسط كل عمود)
    const cols = [];
    for (let x = 0; x < W; x++) {
      let s = 0;
      for (let y = 0; y < H; y++) s += lum((y * W + x) * 4);
      cols.push(s / H);
    }
    const mx = (W - 1) / 2, my = cols.reduce((a, b) => a + b, 0) / W;
    let num = 0, den = 0;
    cols.forEach((v, x) => { num += (x - mx) * (v - my); den += (x - mx) ** 2; });
    const slope = den ? num / den : 0;
    const span = Math.max(...cols) - Math.min(...cols) || 1;
    const slopeNorm = (slope * (W - 1)) / span;

    // نسبة الأخضر/الأحمر
    let g = 0, r = 0;
    for (let i = 0; i < px.length; i += 4) {
      if (isGreen(i)) g++;
      else if (isRed(i)) r++;
    }
    const total = g + r || 1;
    const greenRatio = g / total;

    // مستويات أفقية: صفوف ذات تباين منخفض (أسطر نصية/خطوط) — تقريبي
    const rowVar = [];
    for (let y = 0; y < H; y++) {
      const row = [];
      for (let x = 0; x < W; x++) row.push(lum((y * W + x) * 4));
      const mean = row.reduce((a, b) => a + b, 0) / W;
      rowVar.push(row.reduce((a, b) => a + (b - mean) ** 2, 0) / W);
    }
    const varAvg = rowVar.reduce((a, b) => a + b, 0) / H;
    const levelsY = [];
    for (let y = 1; y < H - 1; y++) {
      if (rowVar[y] < varAvg * 0.45 && rowVar[y] < rowVar[y - 1] && rowVar[y] <= rowVar[y + 1]) levelsY.push(y);
    }

    let trend = "أفقي / غير واضح";
    if (slopeNorm > 0.12) trend = "صاعد";
    else if (slopeNorm < -0.12) trend = "هابط";
    else if (Math.abs(slopeNorm) <= 0.12) trend = "جانبي / أفقي";

    const sentiment = greenRatio > 0.6 ? "ضغط شرائي (شموع خضراء غالباً)"
      : greenRatio < 0.4 ? "ضغط بيعي (شموع حمراء غالباً)"
      : "متوازن بين الشراء والبيع";

    return {
      trend, sentiment, slopeNorm: +slopeNorm.toFixed(3),
      greenRatio: Math.round(greenRatio * 100),
      levels: Math.min(levelsY.length, 8),
      approx: true,
    };
  }

  /* توليد خلاصة عربية */
  function summary(res) {
    const lines = [
      `الاتجاه العام المرئي في الصورة: ${res.trend}.`,
      `لون الشموع: ${res.sentiment} (الأخضر ≈ ${res.greenRatio}%).`,
      `عدد الخطوط الأفقية المرشحة كمستويات (دعم/مقاومة): ${res.levels}.`,
    ];
    let adv = "لا يمكن تحديد إشارة موثوقة من الصورة وحدها.";
    if (res.trend === "صاعد" && res.greenRatio >= 55) adv = "صورة توحي بزخم صاعد، لكن التأكيد يحتاج مؤشرات حقيقية.";
    else if (res.trend === "هابط" && res.greenRatio <= 45) adv = "صورة توحي بزخم هابط، لكن التأكيد يحتاج مؤشرات حقيقية.";
    lines.push(adv);
    lines.push("هذا تحليل محلي تقريبي للصورة نفسها، وليس قراءة بيانات سوقية — استخدمه تعليمياً فقط.");
    return lines;
  }

  return { loadImage, analyze, summary };
});
