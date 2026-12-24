/* AND TV Mobile : ouvre l'application même sans réseau. Toujours la version en ligne quand Internet répond.
   Seule la page de la télécommande et ses icônes sont gardées : les autres pages du dépôt, l'APK et les fichiers de version passent sans être touchés. */
var C = "and-tv-mobile-1", G = ["./", "manifest.json", "icone-mobile-180.png", "icone-mobile-192.png", "icone-mobile-512.png"];
self.addEventListener("install", function (e) { self.skipWaiting(); e.waitUntil(caches.open(C).then(function (c) { return c.addAll(G.map(function (u) { return new Request(u, { cache: "reload" }); })); })); });
self.addEventListener("activate", function (e) { e.waitUntil(caches.keys().then(function (L) { return Promise.all(L.map(function (k) { return k.indexOf("and-tv-mobile-") === 0 && k !== C ? caches.delete(k) : 0; })); }).then(function () { return self.clients.claim(); })); });
self.addEventListener("fetch", function (e) {
  var r = e.request, u = new URL(r.url), base = new URL("./", self.registration.scope); if (r.method !== "GET" || u.origin !== base.origin) return; var f = u.pathname.slice(base.pathname.length); if (u.pathname.indexOf(base.pathname) !== 0) return;
  if (r.mode === "navigate" && (f === "" || f === "index.html")) return e.respondWith(new Promise(function (ok) {
    var rendu = 0, mem = function () { return caches.match(new URL("./", base).href).then(function (x) { if (x && !rendu) { rendu = 1; ok(x); } return x; }); }, t = setTimeout(mem, 4000);
    fetch(base.href, { cache: "no-cache" }).then(function (x) { clearTimeout(t); if (x.ok) { var y = x.clone(); caches.open(C).then(function (c) { c.put(base.href, y); }); } if (!rendu) { rendu = 1; ok(x); } }, function () { clearTimeout(t); mem().then(function (x) { if (!x && !rendu) { rendu = 1; ok(Response.error()); } }); }); }));
  if (/^(manifest\.json|icone-mobile-[\w-]+\.png)$/.test(f)) e.respondWith(fetch(r).then(function (x) { if (x.ok) { var y = x.clone(); caches.open(C).then(function (c) { c.put(r, y); }); } return x; }, function () { return caches.match(r, { ignoreSearch: true }); }));
});
