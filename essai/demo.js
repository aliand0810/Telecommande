/* AND TV — aperçu HTML : catalogue de démonstration et lecteur simulé.
   Ce fichier n'existe que dans l'aperçu ; la vraie appli de la télé ne l'a pas.
   Il répond à la place du serveur IPTV pour l'adresse https://demo.andtv (aucune connexion réelle). */
(function () {
  var DEMO = "https://demo.andtv";
  /* catalogue de démonstration installé au premier lancement */
  try {
    if (!localStorage.getItem("onda_cats") && localStorage.getItem("onda_webNoDemo") !== "1") {
      localStorage.setItem("onda_cats", JSON.stringify([{ id: "demo", type: "xtream", name: "Démo AND TV", server: DEMO, user: "demo", pass: "demo", fmt: "m3u8", fav: true }]));
      localStorage.setItem("onda_active", JSON.stringify("demo"));
    }
  } catch (e) {}

  var GEN = ["Action", "Comédie", "Drame", "Science-fiction", "Animation", "Thriller", "Documentaire", "Horreur", "Famille", "Aventure"];
  var WORDS = ["Ombre", "Horizon", "Dernier", "Royaume", "Nuit", "Écho", "Tempête", "Lumière", "Secret", "Voyage", "Cité", "Fleuve", "Code", "Étoile", "Mirage"];
  function rnd(i) { var x = Math.sin(i * 9301 + 49297) * 233280; return x - Math.floor(x); }
  function pick(a, i, k) { return a[Math.floor(rnd(i * 7 + (k || 0)) * a.length)]; }
  function title(i) { return pick(["Le", "La", "L'", "Les"], i, 1) + " " + pick(WORDS, i, 2) + (i % 3 ? "" : " " + (i % 7 + 2)); }
  function hsl(h, s, l) { return "hsl(" + Math.round(h) + "," + s + "%," + l + "%)"; }
  /* affiche abstraite, sans texte (comme une vraie pochette sans titre) */
  function poster(i) {
    var h = (i * 49) % 360, c1 = hsl(h, 70, 52), c2 = hsl((h + 50) % 360, 75, 20);
    var svg = '<svg xmlns="http://www.w3.org/2000/svg" width="300" height="450" viewBox="0 0 300 450"><defs><linearGradient id="g" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="' + c1 + '"/><stop offset="1" stop-color="' + c2 + '"/></linearGradient></defs>' +
      '<rect width="300" height="450" fill="url(#g)"/><circle cx="' + (60 + i * 37 % 180) + '" cy="' + (120 + i * 53 % 160) + '" r="' + (50 + i % 60) + '" fill="#fff" opacity=".16"/>' +
      '<circle cx="220" cy="320" r="' + (70 + i % 40) + '" fill="#000" opacity=".18"/><path d="M0 ' + (300 + i % 80) + ' Q150 ' + (220 + i % 90) + ' 300 ' + (320 + i % 60) + ' V450 H0Z" fill="#000" opacity=".28"/></svg>';
    return "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg);
  }
  function logo(i) {
    var c = ["#1f4fff", "#e5122b", "#00a86b", "#ff6a00", "#7b2cff", "#00b4d8", "#d4a017", "#c2185b"][i % 8];
    var svg = '<svg xmlns="http://www.w3.org/2000/svg" width="240" height="160"><rect x="10" y="20" width="220" height="120" rx="26" fill="' + c + '"/><text x="120" y="98" font-family="Arial" font-weight="900" font-size="54" fill="#fff" text-anchor="middle">' + (i + 1) + '</text></svg>';
    return "data:image/svg+xml;charset=utf-8," + encodeURIComponent(svg);
  }
  var CH = ["TF1 FHD", "France 2 HD", "France 3", "Canal 4 SD", "France 5 FHD", "M6 HD", "Arte", "C8", "W9", "TMC", "TFX", "NRJ12", "LCP", "France 4", "BFM TV", "CNews",
    "CStar", "Gulli", "Tiji", "Canal J", "Ciné+ Frisson", "OCS Choc", "13e Rue", "Sport 1 4K", "Sport 2 FHD", "Info 24", "Docu+ HD", "Musique Live", "Cuisine TV", "Voyage HD"];
  var LIVECAT = ["TNT", "Jeunesse", "Cinéma", "Sport", "Info", "Découverte"];
  function liveCat(n) { return /Gulli|Tiji|Canal J/.test(n) ? 1 : /Ciné|OCS|13e/.test(n) ? 2 : /Sport/.test(n) ? 3 : /BFM|CNews|Info|LCP/.test(n) ? 4 : /Docu|Voyage|Cuisine|Musique/.test(n) ? 5 : 0; }
  var NOW = function () { return Math.floor(Date.now() / 1000); };
  function b64(s) { try { return btoa(unescape(encodeURIComponent(s))); } catch (e) { return ""; } }
  var PROGS = ["Journal de 13h", "Les Feux du soir", "Magazine santé", "Jeu : Le Grand Quiz", "Journal de 20h", "Film : Le Grand Voyage", "Documentaire : Océans", "Série : Section enquêtes", "Dessin animé : Les Petits Robots", "Match en direct"];
  function epg(sid) {
    var now = NOW(), st = now - now % 3600 - 3 * 86400, k = 0, out = [];
    while (st < now + 6 * 3600) { var dur = k % 3 ? 3600 : 5400, t = PROGS[(k + sid) % PROGS.length];
      out.push({ title: b64(t), description: b64("Description de « " + t + " » sur " + CH[sid % CH.length] + "."), start: new Date(st * 1000).toISOString().replace("T", " ").slice(0, 19), end: new Date((st + dur) * 1000).toISOString().replace("T", " ").slice(0, 19),
        start_timestamp: String(st), stop_timestamp: String(st + dur), has_archive: st + dur < now ? 1 : 0, now_playing: st <= now && now < st + dur ? 1 : 0 });
      st += dur; k++; }
    return out;
  }
  function api(q) {
    var a = q.action || "";
    if (!a) return { user_info: { auth: 1, status: "Active", exp_date: String(NOW() + 200 * 86400), max_connections: "1" }, server_info: { url: "demo.andtv" } };
    if (a === "get_live_categories") return LIVECAT.map(function (g, i) { return { category_id: String(i), category_name: "|FR| " + g.toUpperCase() }; });
    if (/_categories$/.test(a)) return GEN.map(function (g, i) { return { category_id: String(i), category_name: (i % 2 ? "|FR| " : "FR - ") + g.toUpperCase() }; });
    if (a === "get_live_streams") return CH.map(function (n, i) { return { name: "|FR| " + n, stream_id: i, num: i + 1, category_id: String(liveCat(n)), stream_icon: logo(i), epg_channel_id: "ch" + i, tv_archive: i < 6 ? 1 : 0, tv_archive_duration: i < 6 ? 7 : 0 }; });
    if (a === "get_vod_streams") { var V = []; for (var i = 0; i < 240; i++) V.push({ name: title(i) + (i % 3 ? " (" + (2005 + (i * 7) % 21) + ")" : ""), stream_id: i, category_id: String(i % 10), stream_icon: poster(i), container_extension: "mp4", rating: String(4 + i % 6) + ".5", added: String(NOW() - i * 5400) }); return V; }
    if (a === "get_series") { var S = []; for (var j = 0; j < 60; j++) S.push({ name: "Série " + title(j + 1000), series_id: j, category_id: String(j % 10), cover: poster(j + 1000), rating: String(6 + j % 4) + ".2" }); return S; }
    if (a === "get_vod_info") { var v = +q.vod_id || 0;
      return { info: { plot: "Dans un monde au bord du chaos, un héros inattendu doit traverser " + title(v).toLowerCase() + " pour sauver ceux qu'il aime. Une aventure spectaculaire et émouvante.", rating: String(5 + v % 5) + ".4", releasedate: (1995 + v % 30) + "-05-01",
        duration: "1h" + ("0" + (30 + v % 29)).slice(-2), genre: GEN[v % 10] + ", Aventure", cast: "Marie Durand, Paul Martin, Léa Bernard", director: "Claire Moreau", backdrop_path: [poster(v + 500)] }, movie_data: { stream_id: v, container_extension: "mp4" } }; }
    if (a === "get_series_info") { var s = +q.series_id || 0, eps = {};
      [1, 2].forEach(function (sn) { eps[sn] = []; for (var e = 1; e <= 6; e++) eps[sn].push({ id: String(s * 1000 + sn * 100 + e), episode_num: e, season: sn, title: "Épisode " + e, container_extension: "mp4", info: { movie_image: poster(s + 2000 + e), duration: "00:4" + e + ":00", plot: "Résumé de l'épisode " + e + " de la saison " + sn + "." } }); });
      return { info: { name: "Série " + title(s + 1000), plot: "Une série captivante en plusieurs saisons.", rating: "8.1", releasedate: "2021", genre: GEN[s % 10], cover: poster(s + 1000), backdrop_path: [poster(s + 1500)] }, seasons: [{ season_number: 1 }, { season_number: 2 }], episodes: eps }; }
    if (a === "get_simple_data_table" || a === "get_short_epg") { var L = epg(+q.stream_id || 0); if (a === "get_short_epg") { var n = NOW(); L = L.filter(function (x) { return +x.stop_timestamp > n; }).slice(0, +q.limit || 4); } return { epg_listings: L }; }
    return [];
  }
  /* remplace le serveur IPTV pour https://demo.andtv (les autres adresses restent bloquées dans l'aperçu) */
  var XO = window.XMLHttpRequest;
  /* version web : une adresse http (serveur IPTV) passe par le relais (proxy) de l'utilisateur, sinon le navigateur la bloque depuis une page https */
  function relay(u) { var p = ""; try { p = JSON.parse(localStorage.getItem("onda_webProxy") || '""'); } catch (e) {}
    if (p && /^http:\/\//i.test(u) && location.protocol === "https:") return p + encodeURIComponent(u); return u; }
  window.__andRelay = relay;
  /* vrai XMLHttpRequest (compatible lecteurs vidéo) ; seules les adresses https://demo.andtv sont simulées */
  function FakeXHR() {
    var x = new XO(), o = x.open, sd = x.send, demo = null;
    function def(k, v) { try { Object.defineProperty(x, k, { value: v, configurable: true, writable: true }); } catch (e) {} }
    x.open = function (m, u) { u = String(u); if (u.indexOf(DEMO) === 0) { demo = u; return; } var a = [].slice.call(arguments); a[1] = relay(u); return o.apply(x, a); };
    x.setRequestHeader = (function (f) { return function () { if (!demo) return f.apply(x, arguments); }; })(x.setRequestHeader);
    x.send = function (b) { if (!demo) return sd.call(x, b);
      var u = demo, q = {}; (u.split("?")[1] || "").split("&").forEach(function (p) { var kv = p.split("="); if (kv[0]) q[decodeURIComponent(kv[0])] = decodeURIComponent((kv[1] || "").replace(/\+/g, " ")); });
      setTimeout(function () { var body = /player_api\.php/.test(u) ? JSON.stringify(api(q)) : /xmltv\.php/.test(u) ? "<tv></tv>" : "";
        def("status", body ? 200 : 404); def("responseText", body); def("response", body); def("readyState", 4);
        try { x.dispatchEvent(new Event("readystatechange")); x.dispatchEvent(new Event("load")); x.dispatchEvent(new Event("loadend")); } catch (e) { if (x.onload) x.onload(); } }, 120); };
    return x;
  }
  window.XMLHttpRequest = FakeXHR;
  window.__ANDTV_DEMO = { poster: poster, logo: logo };
})();
