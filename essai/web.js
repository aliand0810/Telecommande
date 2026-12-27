/* AND TV — version web (aperçu d'essai) : vrai lecteur vidéo dans le navigateur, relais (proxy), boutons tactiles et réglages web.
   La télé, elle, garde son lecteur Android : ce fichier n'existe que dans la version web. */
(function () {
  var DEMO = "https://demo.andtv";
  function ls(k, v) { try { if (v === undefined) return JSON.parse(localStorage.getItem(k)); localStorage.setItem(k, JSON.stringify(v)); } catch (e) { return null; } }
  function esc(s) { return String(s == null ? "" : s).replace(/[&<>"']/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]; }); }
  function relay(u) { return window.__andRelay ? window.__andRelay(u) : u; }
  function loadJs(src) { return new Promise(function (ok, ko) { var s = document.createElement("script"); s.src = src; s.onload = ok; s.onerror = ko; document.head.appendChild(s); }); }
  var HLS = "https://cdnjs.cloudflare.com/ajax/libs/hls.js/1.5.13/hls.min.js", MPEGTS = "https://cdn.jsdelivr.net/npm/mpegts.js@1.7.3/dist/mpegts.min.js";

  /* ---------- styles ---------- */
  var st = document.createElement("style");
  st.textContent =
    "#wbP{position:fixed;inset:0;z-index:2147483000;display:none;background:#000;color:#fff;font-family:Inter,Roboto,sans-serif}#wbP.on{display:block}" +
    "#wbP video{position:absolute;inset:0;width:100%;height:100%;background:#000;object-fit:contain}" +
    "#wbP .wbTop{position:absolute;left:2vw;top:3vh;right:2vw;display:flex;align-items:center;gap:1vw;transition:opacity .3s}" +
    "#wbP .wbTop img{width:5vw;height:3.4vw;object-fit:contain;background:rgba(255,255,255,.9);border-radius:.6vw;padding:.3vw}" +
    "#wbP .wbTop b{font-size:clamp(16px,1.8vw,30px)}#wbP .wbTop small{display:block;font-size:clamp(12px,.95vw,16px);opacity:.75}" +
    "#wbP .wbTop .sp{flex:1}#wbP .wbBtn{background:rgba(20,22,30,.85);color:#fff;border:0;border-radius:99px;padding:10px 16px;font:600 14px Inter,Roboto,sans-serif;cursor:pointer;min-height:44px}" +
    "#wbP .wbBtn:focus-visible,#wbP .wbBtn:hover{background:#fff;color:#000}" +
    "#wbP .wbMsg{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);max-width:min(640px,90vw);text-align:center;background:rgba(14,16,22,.94);border-radius:16px;padding:22px 24px;font-size:15px;line-height:1.5;display:none}" +
    "#wbP .wbMsg.on{display:block}#wbP .wbMsg b{display:block;font-size:18px;margin-bottom:6px}#wbP .wbMsg a{color:#7df9ff}" +
    "#wbP .wbLd{position:absolute;left:50%;top:50%;width:54px;height:54px;margin:-27px 0 0 -27px;border:4px solid rgba(255,255,255,.2);border-top-color:#fff;border-radius:50%;animation:wbSpin 1s linear infinite;display:none}#wbP .wbLd.on{display:block}" +
    "@keyframes wbSpin{to{transform:rotate(360deg)}}#wbP.idle .wbTop{opacity:0}" +
    "#dmBan{display:none!important}#wbBan{position:fixed;left:10px;bottom:10px;z-index:2147482000;background:rgba(20,22,30,.94);color:#fff;font:600 12px/1.3 Inter,Roboto,sans-serif;padding:9px 13px;border-radius:99px;box-shadow:0 0 0 1px rgba(255,255,255,.18);cursor:pointer;border:0}" +
    "#wbBack{position:fixed;right:12px;bottom:12px;z-index:2147482500;display:none;width:52px;height:52px;border-radius:50%;border:0;background:rgba(20,22,30,.92);color:#fff;font-size:24px;box-shadow:0 0 0 1px rgba(255,255,255,.2)}" +
    "body.wbTouch #wbBack{display:block}" +
    "#wbSet{position:fixed;inset:0;z-index:2147483100;display:none;background:rgba(0,0,0,.7);align-items:center;justify-content:center;font-family:Inter,Roboto,sans-serif}#wbSet.on{display:flex}" +
    "#wbSet .bx{width:min(620px,94vw);max-height:92vh;overflow:auto;background:#12141b;color:#fff;border-radius:18px;padding:22px 22px 18px;box-shadow:0 0 0 1px rgba(255,255,255,.1)}" +
    "#wbSet h2{margin:0 0 4px;font-size:22px}#wbSet p{margin:6px 0 12px;font-size:14px;line-height:1.5;color:rgba(255,255,255,.78)}#wbSet h3{font-size:15px;margin:18px 0 6px}" +
    "#wbSet input{width:100%;box-sizing:border-box;font:16px Inter,Roboto,sans-serif;padding:12px;border-radius:10px;border:1px solid rgba(255,255,255,.2);background:#0b0c10;color:#fff}" +
    "#wbSet .row{display:flex;gap:8px;flex-wrap:wrap;margin-top:10px}#wbSet button{min-height:44px;padding:10px 16px;border-radius:10px;border:0;font:600 14px Inter,Roboto,sans-serif;cursor:pointer;background:rgba(255,255,255,.12);color:#fff}" +
    "#wbSet button.pr{background:#fff;color:#000}#wbSet .ok{min-height:20px;font-size:14px;margin-top:8px;color:#7df9ff}#wbSet ul{margin:6px 0;padding-left:18px;font-size:14px;line-height:1.6;color:rgba(255,255,255,.8)}" +
    "#wbRot{position:fixed;inset:0;z-index:2147483200;display:none;background:#08080b;color:#fff;align-items:center;justify-content:center;text-align:center;font:600 17px/1.5 Inter,Roboto,sans-serif;padding:30px}" +
    "@media (orientation:portrait) and (max-width:820px){body.wbTouch:not(.wbRotOk) #wbRot{display:flex}}";
  document.head.appendChild(st);

  /* ---------- lecteur ---------- */
  var box = document.createElement("div"); box.id = "wbP";
  box.innerHTML = '<video playsinline webkit-playsinline></video><div class="wbLd"></div>' +
    '<div class="wbTop"><img alt=""><div><b></b><small></small></div><span class="sp"></span>' +
    '<button class="wbBtn" data-w="prev" title="Chaîne précédente (P−)">▲ P−</button><button class="wbBtn" data-w="next" title="Chaîne suivante (P+)">▼ P+</button>' +
    '<button class="wbBtn" data-w="fs" title="Plein écran">⛶</button><button class="wbBtn" data-w="close" title="Fermer (Échap)">✕</button></div>' +
    '<div class="wbMsg"></div>';
  document.body.appendChild(box);
  var V = box.querySelector("video"), P = { on: false, list: [], i: 0, live: false, hls: null, ts: null, idle: 0, tries: 0 };
  function msg(h) { var m = box.querySelector(".wbMsg"); if (!h) { m.classList.remove("on"); return; } m.innerHTML = h; m.classList.add("on"); }
  function load(on) { box.querySelector(".wbLd").classList.toggle("on", !!on); }
  function teardown() { P.tour = (P.tour || 0) + 1; try { if (P.hls) P.hls.destroy(); } catch (e) {} try { if (P.ts) { P.ts.destroy(); } } catch (e) {} P.hls = P.ts = null; try { V.pause(); V.removeAttribute("src"); V.load(); } catch (e) {} }
  function kind(u) { return /\.m3u8(\?|$)/i.test(u) ? "hls" : /\.ts(\?|$)/i.test(u) || /\/live\/[^/]+\/[^/]+\/\d+$/.test(u) ? "ts" : "file"; }
  function vlcLink(u) { return "vlc://" + u; }
  function fail(why, u) {
    load(false); var mixed = /^http:\/\//i.test(u) && location.protocol === "https:" && !ls("onda_webProxy");
    msg("<b>Lecture impossible dans le navigateur</b>" + esc(why) + "<br><br>" +
      (mixed ? "Ton serveur est en http : il faut le <b>relais (proxy)</b>. Clique sur le bouton « Version web » en bas à gauche pour le régler.<br><br>" : "") +
      "Les films en <b>MKV / x265 / son AC3</b> ne sont lisibles par aucun navigateur : sur la télé, AND TV les lit sans problème.<br><br>" +
      '<a href="' + esc(vlcLink(u)) + '">Ouvrir dans VLC</a> · <a href="#" data-w="close">Fermer</a>');
  }
  function start() {
    var it = P.list[P.i] || {}, u = String(it.u || ""), n = it.n || P.title || "Lecture";
    teardown(); msg(""); load(true); P.tries = 0;
    var lg = box.querySelector(".wbTop img"); if (it.logo) { lg.src = it.logo; lg.style.display = ""; } else lg.style.display = "none";
    box.querySelector(".wbTop b").textContent = String(n).replace(/^\s*\|?[A-Z]{2}\|\s*/, "");
    box.querySelector(".wbTop small").textContent = P.live ? "En direct · " + (P.i + 1) + " / " + P.list.length : "Film / épisode";
    box.querySelectorAll('[data-w="prev"],[data-w="next"]').forEach(function (b) { b.style.display = P.live && P.list.length > 1 ? "" : "none"; });
    box.classList.add("on"); P.on = true; wake(); teardown(); var moi = P.tour, parti = function () { return !P.on || moi !== P.tour; };
    if (u.indexOf(DEMO) === 0) return demo(it);
    var src = relay(u), k = kind(u);
    if (k === "ts" && /\.ts$/i.test(u) === false && /\/live\//.test(u)) { src = relay(u + ".m3u8"); k = "hls"; }
    if (k === "hls") {
      if (V.canPlayType("application/vnd.apple.mpegurl")) { V.src = src; V.play().catch(function () {}); return; }
      loadJs(HLS).then(function () { if (parti()) return; if (!window.Hls || !Hls.isSupported()) { V.src = src; V.play().catch(function () {}); return; }
        P.hls = new Hls({ maxBufferLength: 60, maxMaxBufferLength: 120, enableWorker: true });
        P.hls.on(Hls.Events.ERROR, function (e, d) { if (d && d.fatal) { if (d.type === "networkError" && P.tries++ < 2) P.hls.startLoad(); else fail(" (" + (d.details || d.type) + ")", u); } });
        P.hls.loadSource(src); P.hls.attachMedia(V); V.play().catch(function () {}); }).catch(function () { fail(" (lecteur HLS non chargé)", u); });
      return; }
    if (k === "ts") { loadJs(MPEGTS).then(function () { if (parti()) return; if (!window.mpegts || !mpegts.getFeatureList().mseLivePlayback) return fail(" (flux TS non pris en charge ici)", u);
        P.ts = mpegts.createPlayer({ type: "mpegts", isLive: true, url: src }); P.ts.attachMediaElement(V); P.ts.load(); P.ts.play();
        P.ts.on(mpegts.Events.ERROR, function (t, d) { fail(" (" + (d || t) + ")", u); }); }).catch(function () { fail(" (lecteur TS non chargé)", u); }); return; }
    V.src = src; V.play().catch(function () {});
  }
  /* catalogue de démonstration : une vidéo libre de droits n'est pas possible hors ligne → fond animé */
  function demo(it) { load(false); V.removeAttribute("src");
    msg("<b>Catalogue de démonstration</b>Ici, ta vraie chaîne ou ton vrai film se lancerait.<br>Ajoute ton propre catalogue dans <b>Mes catalogues</b> (bouton « Version web » pour le relais) pour regarder pour de vrai."); }
  V.addEventListener("playing", function () { load(false); msg(""); });
  V.addEventListener("waiting", function () { load(true); });
  V.addEventListener("error", function () { var it = P.list[P.i] || {}; if (it.u && it.u.indexOf(DEMO) !== 0) fail(" (format ou accès refusé)", it.u); });
  function close() { teardown(); box.classList.remove("on"); P.on = false; msg(""); load(false); try { if (document.fullscreenElement) document.exitFullscreen(); } catch (e) {} }
  function zap(d) { if (!P.live || P.list.length < 2) return; P.i = (P.i + d + P.list.length) % P.list.length; start(); }
  function wake() { box.classList.remove("idle"); clearTimeout(P.idle); P.idle = setTimeout(function () { if (P.on && !V.paused) box.classList.add("idle"); }, 3500); }
  box.addEventListener("mousemove", wake); box.addEventListener("touchstart", wake, { passive: true });
  box.addEventListener("click", function (e) { var b = e.target.closest("[data-w]"); if (!b) { wake(); return; } e.preventDefault(); var w = b.dataset.w;
    if (w === "close") close(); else if (w === "next") zap(1); else if (w === "prev") zap(-1);
    else if (w === "fs") { try { if (document.fullscreenElement) document.exitFullscreen(); else (box.requestFullscreen || box.webkitRequestFullscreen).call(box); } catch (x) { try { V.webkitEnterFullscreen(); } catch (y) {} } } });
  document.addEventListener("keydown", function (e) { if (!P.on) return; var k = e.key; wake();
    if (k === "Escape" || k === "Backspace" || k === "BrowserBack") { e.preventDefault(); e.stopPropagation(); close(); }
    else if (k === "PageUp" || k === "ArrowDown" || k === "ChannelUp") { e.preventDefault(); e.stopPropagation(); zap(1); }
    else if (k === "PageDown" || k === "ArrowUp" || k === "ChannelDown") { e.preventDefault(); e.stopPropagation(); zap(-1); }
    else if (k === " " || k === "Enter") { e.preventDefault(); e.stopPropagation(); if (V.paused) V.play().catch(function () {}); else V.pause(); }
    else if (k === "ArrowRight" && !P.live) { e.preventDefault(); e.stopPropagation(); V.currentTime += 10; }
    else if (k === "ArrowLeft" && !P.live) { e.preventDefault(); e.stopPropagation(); V.currentTime -= 10; }
    else { e.stopPropagation(); }
  }, true);

  /* ---------- aperçu des Directs (petite vidéo à droite de la liste) ---------- */
  var pv = document.createElement("video"); pv.muted = true; pv.playsInline = true; pv.setAttribute("playsinline", "");
  pv.style.cssText = "position:fixed;z-index:50;background:#000;object-fit:contain;border-radius:12px;display:none;pointer-events:none"; document.body.appendChild(pv);
  var PV = { hls: null };
  function pvStop() { PV.n = (PV.n || 0) + 1; try { if (PV.hls) PV.hls.destroy(); } catch (e) {} PV.hls = null; try { pv.pause(); pv.removeAttribute("src"); pv.load(); } catch (e) {} pv.style.display = "none"; }
  function pvStart(u, x, y, w, h) { pvStop(); pv.style.left = x + "px"; pv.style.top = y + "px"; pv.style.width = w + "px"; pv.style.height = h + "px";
    if (!u || u.indexOf(DEMO) === 0) { setTimeout(function () { try { onPreviewState("playing"); } catch (e) {} }, 300); return; }
    var src = relay(/\/live\/.+\/\d+$/.test(u) ? u + ".m3u8" : u); pv.style.display = "block";
    var ok = function () { try { onPreviewState("playing"); } catch (e) {} };
    pv.onplaying = ok; pv.onerror = function () { try { onPreviewState("error"); } catch (e) {} pv.style.display = "none"; };
    if (pv.canPlayType("application/vnd.apple.mpegurl") || !/\.m3u8/i.test(src)) { pv.src = src; pv.play().catch(function () {}); return; }
    var pn = PV.n; loadJs(HLS).then(function () { if (pn !== PV.n || !window.Hls || !Hls.isSupported()) return; PV.hls = new Hls({ maxBufferLength: 10 }); PV.hls.on(Hls.Events.ERROR, function (e, d) { if (d && d.fatal) { pvStop(); try { onPreviewState("error"); } catch (x) {} } }); PV.hls.loadSource(src); PV.hls.attachMedia(pv); pv.play().catch(function () {}); }).catch(function () {}); }

  function install() {
    if (!window.A) return setTimeout(install, 150);
    var demoPlay = A.play;
    A.play = function (u, t, l, i) { if (String(u).indexOf(DEMO) === 0 && demoPlay) { pvStop(); return demoPlay.apply(A, arguments); } var L = []; try { L = JSON.parse(l) || []; } catch (e) {} P.list = L.length ? L : [{ u: u, n: t }]; P.i = Math.max(0, Math.min(P.list.length - 1, +i || 0)); if (P.list[P.i] && P.list[P.i].u !== u) P.list[P.i] = { u: u, n: t, logo: (P.list[P.i] || {}).logo };
      P.title = t; P.live = /\/live\//.test(u) || /^https:\/\/demo\.andtv\/live/.test(u) || (L.length > 1 && !/\/(movie|series)\//.test(u)); pvStop(); start(); };
    A.playExternal = function (u) { location.href = vlcLink(u); };
    A.preview = pvStart; A.stopPreview = pvStop;
  }
  install();
  /* le catalogue se charge à la première visite des Directs : on le fait tout de suite */
  setTimeout(function () { try { if (activeId && !data[activeId] && cur === "home") { go("live"); setTimeout(function () { if (cur === "live") go("home"); }, 1800); } } catch (e) {} }, 1200);

  /* ---------- tactile : bouton Retour, conseil de tourner l'écran ---------- */
  var touch = ("ontouchstart" in window) || navigator.maxTouchPoints > 0;
  if (touch) document.body.classList.add("wbTouch");
  var back = document.createElement("button"); back.id = "wbBack"; back.title = "Retour"; back.textContent = "⟵";
  back.onclick = function () { if (P.on) return close(); try { if (window.onTvBack && onTvBack()) return; } catch (e) {} try { if (cur !== "home") { go("home"); setFocus(document.querySelector('.tab[data-v="home"]')); } } catch (e) {} };
  document.body.appendChild(back);
  var rot = document.createElement("div"); rot.id = "wbRot"; rot.innerHTML = '<div>📱↻<br>Tourne ton téléphone à l\'horizontale<br>AND TV est conçu pour un écran large.<br><br><button class="wbBtn" style="background:#fff;color:#000;border:0;border-radius:99px;padding:12px 18px;font:600 15px Inter,sans-serif">Continuer quand même</button></div>';
  rot.querySelector("button").onclick = function () { document.body.classList.add("wbRotOk"); }; document.body.appendChild(rot);

  /* ---------- bouton et panneau « Version web » ---------- */
  var ban = document.createElement("button"); ban.id = "wbBan"; ban.textContent = "🧪 Aperçu d'essai · Version web";
  document.body.appendChild(ban);
  var set = document.createElement("div"); set.id = "wbSet"; document.body.appendChild(set);
  function paintSet() {
    var px = ls("onda_webProxy") || "", demoOn = (ls("onda_cats") || []).some(function (c) { return c.server === DEMO; });
    set.innerHTML = '<div class="bx" role="dialog" aria-label="Version web">' +
      "<h2>🧪 AND TV · version web</h2><p>Aperçu d'essai : la même interface que sur ta télé, utilisable sur ordinateur, iPhone, tablette et dans le navigateur de la télé. Tes catalogues et réglages restent dans <b>ce</b> navigateur.</p>" +
      "<h3>Relais (proxy) pour ton serveur IPTV</h3><p>Ton fournisseur est en http : depuis une page https, le navigateur le bloque. Colle l'adresse de ton relais Cloudflare (celui créé pour Onda Player), sous la forme <code>https://onda-proxy…workers.dev/?k=…&amp;url=</code>. Elle reste uniquement sur cet appareil.</p>" +
      '<input id="wbPx" type="url" autocomplete="off" spellcheck="false" placeholder="https://onda-proxy.xxxx.workers.dev/?k=MOT-SECRET&amp;url=" value="' + esc(px) + '">' +
      '<div class="row"><button class="pr" data-s="save">Enregistrer</button><button data-s="test">Tester le relais</button><button data-s="clear">Effacer</button></div><div class="ok" id="wbOk"></div>' +
      "<h3>Catalogue de démonstration</h3><p>" + (demoOn ? "Présent dans Mes catalogues." : "Retiré.") + '</p><div class="row"><button data-s="demo">' + (demoOn ? "Retirer la démo" : "Remettre la démo") + "</button></div>" +
      "<h3>L'avoir comme une appli</h3><ul><li><b>iPhone / iPad</b> : Safari → Partager → « Sur l'écran d'accueil ».</li><li><b>PC</b> (Chrome, Edge) : icône « Installer » dans la barre d'adresse.</li><li><b>Clavier</b> : flèches, Entrée = OK, Échap = Retour, Page↑/Page↓ = P+/P−.</li></ul>" +
      "<h3>Limites de l'aperçu</h3><ul><li>Les films MKV / x265 / AC3 ne se lisent pas dans un navigateur (ils marchent sur la télé, ou avec « Ouvrir dans VLC »).</li><li>Les fonctions propres à la télé (son, signalétique au démarrage, tableau technique, installation d'applis) restent sur la télé.</li></ul>" +
      '<div class="row"><button class="pr" data-s="close">Fermer</button></div></div>';
  }
  ban.onclick = function () { paintSet(); set.classList.add("on"); setTimeout(function () { var i = document.getElementById("wbPx"); if (i) i.focus(); }, 50); };
  set.addEventListener("keydown", function (e) { e.stopPropagation(); if (e.key === "Escape") set.classList.remove("on"); }, true);
  set.addEventListener("click", function (e) { var b = e.target.closest("[data-s]"); if (!b) { if (e.target === set) set.classList.remove("on"); return; } var a = b.dataset.s, ok = document.getElementById("wbOk"), px = (document.getElementById("wbPx") || {}).value || "";
    if (a === "close") set.classList.remove("on");
    if (a === "save") { px = px.trim(); if (px && !/^https:\/\//i.test(px)) { ok.textContent = "L'adresse doit commencer par https://"; return; } if (px && !/[=\/]$/.test(px)) px += (px.indexOf("?") < 0 ? "?url=" : "&url="); ls("onda_webProxy", px); ok.textContent = px ? "✓ Relais enregistré sur cet appareil" : "Relais effacé"; }
    if (a === "clear") { ls("onda_webProxy", ""); document.getElementById("wbPx").value = ""; ok.textContent = "Relais effacé"; }
    if (a === "test") { if (!px) { ok.textContent = "Colle d'abord l'adresse du relais"; return; } ok.textContent = "Test en cours…";
      fetch(px.trim() + encodeURIComponent("onda:ping")).then(function (r) { return r.text(); }).then(function (t) { ok.textContent = /onda/.test(t) ? "✓ Relais Onda détecté : il répond" : "Le relais répond, mais pas comme prévu : vérifie l'adresse"; }).catch(function () { ok.textContent = "Pas de réponse du relais : vérifie l'adresse et le mot secret"; }); }
    if (a === "demo") { var c = ls("onda_cats") || [], has = c.some(function (x) { return x.server === DEMO; });
      if (has) { c = c.filter(function (x) { return x.server !== DEMO; }); try { localStorage.setItem("onda_webNoDemo", "1"); } catch (x) {} }
      else c.push({ id: "demo", type: "xtream", name: "Démo AND TV", server: DEMO, user: "demo", pass: "demo", fmt: "m3u8" });
      ls("onda_cats", c); if (!has || !c.length) ls("onda_active", "demo"); else if (ls("onda_active") === "demo") ls("onda_active", c[0].id);
      ok.textContent = has ? "Démo retirée : la page se recharge…" : "Démo remise : la page se recharge…"; setTimeout(function () { location.reload(); }, 700); }
  });
})();
