/* SPIREX — Service Worker: تخزين مؤقت مع تحديث تلقائي للواجهة */
const CACHE = "spirex-free-v2";
const ASSETS = [
  "./", "./index.html", "./style.css", "./app.js",
  "./js/indicators.js", "./js/engine.js", "./js/data.js", "./js/chart.js", "./js/vision.js",
  "./manifest.webmanifest", "./icons/icon.svg",
];
self.addEventListener("install", (e) => {
  e.waitUntil(caches.open(CACHE).then((c) => c.addAll(ASSETS)).then(() => self.skipWaiting()));
});
self.addEventListener("activate", (e) => {
  e.waitUntil(caches.keys().then((keys) => Promise.all(keys.filter((k) => k !== CACHE).map((k) => caches.delete(k)))).then(() => self.clients.claim()));
});
self.addEventListener("fetch", (e) => {
  const url = new URL(e.request.url);
  // الملفات المحلية فقط (بيانات السوق تمر مباشرة من الشبكة)
  if (url.origin !== location.origin) return;
  // index.html: الشبكة أولاً لضمان وصول التحديثات، مع الرجوع للكاش
  if (e.request.mode === "navigate" || url.pathname.endsWith("index.html")) {
    e.respondWith(
      fetch(e.request)
        .then((r) => { const copy = r.clone(); caches.open(CACHE).then((c) => c.put("./index.html", copy)); return r; })
        .catch(() => caches.match("./index.html").then((r) => r || caches.match("./")))
    );
    return;
  }
  // بقية الأصول: كاش أولاً ثم الشبكة
  e.respondWith(
    caches.match(e.request).then((r) => r || fetch(e.request).then((res) => {
      const copy = res.clone();
      caches.open(CACHE).then((c) => c.put(e.request, copy));
      return res;
    }))
  );
});
