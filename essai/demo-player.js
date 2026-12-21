/* AND TV — aperçu HTML : lecteur simulé (la vraie télé utilise son lecteur Android).
   ▲▼ ou P+/P− : chaîne suivante/précédente · i : infos · Retour/Échap : fermer */
(function () {
  var box = document.createElement("div"); box.id = "dmP";
  box.innerHTML = '<div class="dmV"></div><div class="dmTop"><img class="dmL" alt=""><div><b class="dmT"></b><small class="dmS"></small></div></div>' +
    '<div class="dmBar"><i></i></div><div class="dmInfo"></div><div class="dmHint">Lecture simulée dans l\'aperçu · P+/P− (Page↑/Page↓) chaîne · i infos · Échap ou Retour : fermer</div>';
  document.body.appendChild(box);
  var st = document.createElement("style");
  st.textContent = "#dmP{position:fixed;inset:0;z-index:2147483000;display:none;background:#000;color:#fff;font-family:Inter,Roboto,sans-serif}" +
    "#dmP.on{display:block}#dmP .dmV{position:absolute;inset:0;background:linear-gradient(120deg,var(--a),var(--b));background-size:300% 300%;animation:dmMove 9s ease-in-out infinite}" +
    "@keyframes dmMove{0%{background-position:0 50%}50%{background-position:100% 50%}100%{background-position:0 50%}}" +
    "#dmP .dmTop{position:absolute;left:3vw;top:4vh;display:flex;align-items:center;gap:1.2vw;background:rgba(0,0,0,.45);padding:1.4vh 1.4vw;border-radius:1vw}" +
    "#dmP .dmL{width:6vw;height:4vw;object-fit:contain}#dmP .dmT{display:block;font-size:2vw}#dmP .dmS{font-size:1vw;opacity:.8}" +
    "#dmP .dmBar{position:absolute;left:3vw;right:3vw;bottom:9vh;height:.5vh;background:rgba(255,255,255,.25);border-radius:1vh}#dmP .dmBar i{display:block;height:100%;width:0;background:#fff;border-radius:1vh}" +
    "#dmP .dmInfo{position:absolute;right:3vw;top:4vh;width:28vw;background:rgba(10,12,18,.92);border-radius:1vw;padding:2vh 1.4vw;font-size:1vw;line-height:1.5;display:none}#dmP .dmInfo.on{display:block}" +
    "#dmP .dmHint{position:absolute;left:0;right:0;bottom:3vh;text-align:center;font-size:.95vw;opacity:.75}" +
    "#dmBan{position:fixed;left:1vw;bottom:1.4vh;z-index:2147482000;background:rgba(20,22,30,.92);color:#fff;font:600 12px/1.3 Inter,Roboto,sans-serif;padding:8px 12px;border-radius:99px;box-shadow:0 0 0 1px rgba(255,255,255,.15);cursor:pointer}" +
    "@media (prefers-reduced-motion:reduce){#dmP .dmV{animation:none}}";
  document.head.appendChild(st);
  var ban = document.createElement("div"); ban.id = "dmBan"; ban.title = "Cliquer pour masquer";
  ban.textContent = "Aperçu HTML · catalogue de démonstration · flèches, Entrée, Échap = télécommande";
  ban.onclick = function () { ban.remove(); }; document.body.appendChild(ban);

  var P = { on: false, list: [], i: 0, t0: 0 };
  function hue(s) { var h = 0; s = String(s || ""); for (var k = 0; k < s.length; k++) h = (h * 31 + s.charCodeAt(k)) % 360; return h; }
  function show() {
    var it = P.list[P.i] || {}, n = it.n || it.t || P.title || "Lecture", h = hue(n);
    box.style.setProperty("--a", "hsl(" + h + ",60%,35%)"); box.style.setProperty("--b", "hsl(" + ((h + 70) % 360) + ",65%,12%)");
    box.querySelector(".dmT").textContent = String(n).replace(/^\s*\|?[A-Z]{2}\|\s*/, "");
    box.querySelector(".dmS").textContent = P.live ? "En direct · chaîne " + (P.i + 1) + " / " + P.list.length : "Film / épisode · lecture simulée";
    var lg = box.querySelector(".dmL"); if (it.logo) { lg.src = it.logo; lg.style.display = ""; } else lg.style.display = "none";
    box.querySelector(".dmInfo").innerHTML = "<b>" + esc(n) + "</b><br>Aperçu HTML : la vraie télé lance ici son lecteur vidéo (ExoPlayer ou Android), avec la fiche i, le tableau technique, la signalétique et le chargement du logo.";
    P.t0 = Date.now(); box.classList.add("on"); P.on = true;
  }
  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; }); }
  function close() { box.classList.remove("on"); box.querySelector(".dmInfo").classList.remove("on"); P.on = false; }
  setInterval(function () { if (!P.on) return; var p = ((Date.now() - P.t0) / 1000 % 60) / 60; box.querySelector(".dmBar i").style.width = (p * 100) + "%"; }, 500);
  function install() {
    if (!window.A) return setTimeout(install, 200);
    A.play = function (u, t, l, i) { var L = []; try { L = JSON.parse(l) || []; } catch (e) {} P.list = L.length ? L : [{ u: u, n: t }]; P.i = Math.max(0, Math.min(P.list.length - 1, +i || 0)); P.title = t; P.live = /\/live\//.test(u) || /\.m3u8|\.ts$/.test(u) && !/\/movie\/|\/series\//.test(u); show(); };
    A.preview = function () { setTimeout(function () { try { onPreviewState("playing"); } catch (e) {} }, 300); };
  }
  install();
  /* l'appli charge le catalogue à la première visite des Directs : on le fait tout de suite pour l'aperçu */
  setTimeout(function () { try { if (activeId && !data[activeId] && cur === "home") { go("live"); setTimeout(function () { if (cur === "live") go("home"); }, 1800); } } catch (e) {} }, 1200);
  document.addEventListener("keydown", function (e) { if (!P.on) return; var k = e.key;
    e.stopPropagation(); e.preventDefault();
    if (k === "Escape" || k === "Backspace") close();
    else if ((k === "ArrowDown" || k === "PageUp") && P.list.length > 1) { P.i = (P.i + 1) % P.list.length; show(); }
    else if ((k === "ArrowUp" || k === "PageDown") && P.list.length > 1) { P.i = (P.i - 1 + P.list.length) % P.list.length; show(); }
    else if (k === "i" || k === "I") box.querySelector(".dmInfo").classList.toggle("on");
  }, true);
  box.addEventListener("click", close);
})();
