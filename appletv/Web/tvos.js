/* AND TV pour Apple TV : tout ce que la page demande à l'application Android, rendu ici.
   Chargé avant la page. Le natif (Pont.swift) n'est appelé que pour le réseau, les fichiers, le guide et la vidéo. */
(function () {
  "use strict";
  if (window.Android) return;
  var T = window.__TVOS || {}, U = T.ui || {}, SP = T.sens || {}, RP = T.reprise || {}, VU = T.vu || {}, CA = T.cats || {}, tw = {};
  function dis(n) { try { webkit.messageHandlers.andtv.postMessage(JSON.stringify([].slice.call(arguments))); } catch (e) {} }
  function demande(n) { try { return prompt(JSON.stringify([].slice.call(arguments))) || ""; } catch (e) { return ""; } }
  function garde(k, o, ms) { clearTimeout(tw[k]); tw[k] = setTimeout(function () { dis("range", k, JSON.stringify(o)); }, ms || 400); }
  function tire(p, q) {   // appel au natif par une adresse andtv://app/__…
    return new Promise(function (ok, ko) {
      var x = new XMLHttpRequest(), s = "/__" + p, d = "?"; for (var k in q || {}) { s += d + k + "=" + encodeURIComponent(q[k]); d = "&"; }
      x.open("GET", s); x.onload = function () { x.status === 200 ? ok(x.responseText) : ko(new Error(x.responseText || "HTTP " + x.status)); };
      x.onerror = function () { ko(new Error("réseau")); }; x.send();
    });
  }
  function rend(id, p) { p.then(function (b) { window.__cb(id, { ok: true, body: b }); }, function (e) { window.__cb(id, { ok: false, error: String(e && e.message || e) }); }); }
  function net(u) { return tire("net", { u: u }); }
  function json(u) { return net(u).then(JSON.parse); }

  /* ---- même largeur de page que sur la Sony ---- */
  function large() { var m = document.querySelector("meta[name=viewport]"), v = "width=1280"; if (m && m.content !== v) m.content = v; }
  document.addEventListener("readystatechange", large); document.addEventListener("DOMContentLoaded", large); setInterval(large, 2000);

  /* ---- sauvegarde : tvOS peut vider le stockage de la page, l'essentiel est gardé aussi par l'application ---- */
  (function () {
    var L = window.localStorage, P = "onda_", t = 0;
    try { if (T.miroir && !L.getItem("onda_cats")) for (var k in T.miroir) if (L.getItem(k) == null) L.setItem(k, T.miroir[k]); } catch (e) {}
    function copie() {
      var A = [], o = {}, n = 0, i, k, v, prem = /^onda_(cats|favs|prof|names|nums|myList|pinned|epgMap|sources|uiTheme|active|act)/;
      try { for (i = 0; i < L.length; i++) { k = L.key(i); if (k.indexOf(P)) continue; v = L.getItem(k); if (v.length < 120000) A.push([prem.test(k) ? 0 : 1, v.length, k, v]); } } catch (e) { return; }
      A.sort(function (a, b) { return a[0] - b[0] || a[1] - b[1]; }).forEach(function (x) { if (n + x[1] < 300000) { n += x[1]; o[x[2]] = x[3]; } });
      if (o.onda_cats) dis("range", "miroir", JSON.stringify(o));
    }
    var _s = Storage.prototype.setItem; Storage.prototype.setItem = function (k) { var r = _s.apply(this, arguments); if (this === L && String(k).indexOf(P) === 0) { if (!t) t = setTimeout(function () { t = 0; copie(); }, 3000); } return r; };
    setTimeout(copie, 20000);
  })();

  /* ---- empreintes et signature : absentes d'une page qui n'est pas en https ---- */
  function sha(b) {
    var K = sha.K, H = [0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19], n = b.length, m = new Uint8Array(((n + 72) >> 6) << 6), w = new Int32Array(64), i, j, v = new DataView(m.buffer);
    if (!K) { K = sha.K = []; for (i = 2; K.length < 64; i++) { for (j = 2; j * j <= i && i % j; j++); if (j * j > i) { var c = Math.cbrt(i); K.push(Math.floor((c - Math.floor(c)) * 4294967296) | 0); } } }
    m.set(b); m[n] = 128; v.setUint32(m.length - 8, Math.floor(n / 536870912)); v.setUint32(m.length - 4, n << 3);
    function r(x, k) { return x >>> k | x << 32 - k; }
    for (j = 0; j < m.length; j += 64) {
      for (i = 0; i < 16; i++) w[i] = v.getInt32(j + i * 4);
      for (; i < 64; i++) w[i] = (r(w[i - 2], 17) ^ r(w[i - 2], 19) ^ w[i - 2] >>> 10) + w[i - 7] + (r(w[i - 15], 7) ^ r(w[i - 15], 18) ^ w[i - 15] >>> 3) + w[i - 16] | 0;
      var h = H.slice(); for (i = 0; i < 64; i++) { var a = h[7] + (r(h[4], 6) ^ r(h[4], 11) ^ r(h[4], 25)) + (h[4] & h[5] ^ ~h[4] & h[6]) + K[i] + w[i] | 0, e = (r(h[0], 2) ^ r(h[0], 13) ^ r(h[0], 22)) + (h[0] & h[1] ^ h[0] & h[2] ^ h[1] & h[2]) | 0; h = [a + e | 0, h[0], h[1], h[2], h[3] + a | 0, h[4], h[5], h[6]]; }
      for (i = 0; i < 8; i++) H[i] = H[i] + h[i] | 0;
    }
    var o = new Uint8Array(32), z = new DataView(o.buffer); for (i = 0; i < 8; i++) z.setInt32(i * 4, H[i]); return o;
  }
  function hexa(b) { return [].map.call(b, function (x) { return ("0" + x.toString(16)).slice(-2); }).join(""); }
  function octets(s) { return new TextEncoder().encode(s); }
  function b64(b) { var s = "", i; for (i = 0; i < b.length; i += 8192) s += String.fromCharCode.apply(null, b.subarray(i, i + 8192)); return btoa(s); }
  function u8(x) { return x instanceof ArrayBuffer ? new Uint8Array(x) : new Uint8Array(x.buffer, x.byteOffset, x.byteLength); }
  if (window.crypto && !crypto.subtle) try { Object.defineProperty(crypto, "subtle", { configurable: true, value: {
    digest: function (a, d) { return Promise.resolve(sha(u8(d)).buffer); },
    importKey: function (f, d) { return Promise.resolve({ k: b64(u8(d)) }); },
    verify: function (a, k, s, d) { return Promise.resolve(demande("verifie", k.k, b64(u8(s)), b64(u8(d))) === "1"); } } }); } catch (e) {}

  /* ---- contrôle des contenus : mêmes règles que sur la Sony ---- */
  var TXT = [[["xxx", "porn*", "hentai", "x rated", "erotiqu*", "erotic*", "erotism*", "softcore", "playboy", "penthouse", "brazzers", "dorcel", "hustler", "redlight", "private tv", "18+", "+18", "for adults", "adults only", "film adulte", "films adultes", "contenu adulte", "contenus adultes", "reserve aux adultes", "chaine adulte", "chaines adultes", "pour adultes", "sexe explicite", "explicit sex", "kamasutra", "film x", "films x"], ["sexe", "sex", "sexy", "sexuel*", "sexual*", "nudite", "nudity", "nue", "nues", "naked", "seduct*", "amant", "amants", "amante", "maitresse", "desir", "desirs", "sensuel*", "sensual*", "prostitu*", "escort*", "strip*", "lingerie", "infidel*", "adulter*", "50 nuances", "cinquante nuances", "fifty shades", "orgie*", "fantasme*", "charnel*", "viol", "viols", "violee", "violees", "rape", "harcel*", "libertin*", "hardcore"]], [["gore", "slasher", "massacre*", "tortur*", "sanglant*", "carnage", "cannibal*", "serial killer", "tueur en serie", "tueurs en serie", "boucherie", "decapit*", "demembr*", "snuff", "splatter", "ultra violent*"], ["guerre", "war", "crime", "crimes", "criminel*", "meurtr*", "murder*", "tueur", "tueurs", "tueuse", "killer*", "tuer", "kill", "assassin*", "zombie*", "vengeanc*", "revenge", "gang", "gangs", "gangster*", "cartel*", "mafia*", "terroris*", "otage", "otages", "fusillade*", "violent*", "violence*", "brutal*", "psychopath*", "survival", "sniper", "baston", "arts martiaux", "martial arts"]], [["trash", "vulgair*", "grossier*", "grossieret*", "crude", "raunchy", "obscen*", "injure*", "insulte*", "juron*", "profanity"], ["stand up", "standup", "one man show", "humour noir", "dark comedy", "deluree", "potache*", "parodie*", "spoof", "gangsta", "rap", "banlieue*", "racaille*", "teen comedy", "comedie adolescente", "american pie", "jackass"]], [["epouvante", "possession", "exorcis*", "paranormal*", "terrifi*", "found footage"], ["fantome*", "ghost*", "hante*", "haunted", "demon", "demons", "demoniaque*", "sorciere*", "witch*", "cauchemar*", "nightmare*", "terreur", "effroi", "surnaturel*", "supernatural", "monstre*", "monster*", "creepy", "angoiss*"]], [["cocaine", "heroine", "heroin", "crack", "overdose", "toxicoman*", "drug addict*", "meth", "methamphetamine*", "junkie*"], ["drogue*", "drug", "drugs", "dealer*", "trafic de drogue", "trafiquant*", "narco*", "cannabis", "marijuana", "weed", "addiction", "alcooli*", "alcoholi*", "ivre", "drunk", "stupefiant*"]]];
  var KW = [[["sex scene", "explicit sex", "erotica", "erotic movie", "softcore", "pornography", "orgy", "sexual content", "sex film", "erotic thriller"], ["nudity", "female nudity", "male nudity", "sex", "sexuality", "prostitution", "prostitute", "stripper", "striptease", "seduction", "adultery", "rape", "sexual abuse", "sexual assault", "brothel", "escort", "sex worker"]], [["gore", "graphic violence", "torture", "splatter", "slasher", "massacre", "decapitation", "dismemberment", "extreme violence", "brutality", "cannibalism", "snuff", "body horror", "violent death", "mutilation"], ["violence", "murder", "serial killer", "blood", "shootout", "gunfight", "war", "fight", "revenge", "assassin", "hitman", "gun violence", "stabbing", "zombie", "martial arts", "gang", "killing", "shooting", "assassination", "execution", "kidnapping", "hostage", "terrorism", "police brutality", "combat", "battle"]], [["profanity", "swearing", "foul language", "obscenity", "vulgarity", "crude humor", "toilet humor", "gross-out comedy", "raunchy comedy", "f word"], ["stand-up comedy", "dark comedy", "black comedy", "adult humor", "insult", "teen comedy", "sex comedy"]], [["supernatural horror", "psychological horror", "jump scare", "demonic possession", "found footage", "possession", "exorcism", "haunting", "folk horror", "creature feature"], ["ghost", "demon", "haunted house", "monster", "evil spirit", "paranormal", "supernatural", "witch", "nightmare", "creepy", "curse", "occult", "suspense", "survival horror", "killer doll"]], [["drug use", "drug addiction", "cocaine", "heroin", "overdose", "crack cocaine", "methamphetamine", "drug abuse", "junkie", "injecting drugs"], ["drugs", "drug dealer", "drug dealing", "marijuana", "cannabis", "alcoholism", "drunkenness", "drug trafficking", "drug cartel", "addiction", "alcohol", "lsd", "ecstasy"]]];
  var FAM = ["sex", "vio", "vul", "peur", "drog"], NOM = ["Sexe / nudité", "Violence", "Langage grossier", "Peur / angoisse", "Drogue / alcool"], MEM = {}, FM = {};
  var KID = ["enfant*", "kids", "kid", "jeunesse", "junior", "dessin*", "cartoon*", "famil*", "animation", "anime"];
  function norm(s) { return " " + String(s == null ? "" : s).toLowerCase().normalize("NFD").replace(/[\u0300-\u036f]/g, "").replace(/[^a-z0-9+]+/g, " ") + " "; }
  function hit(t, L) { for (var i = 0; i < L.length; i++) { var m = L[i]; if (m === "18+" || m === "+18") { if (t.indexOf(m) >= 0) return m; continue; } var e = m.slice(-1) === "*", r = e ? m.slice(0, -1) : m, q = norm(r).trim(); if (t.indexOf(e ? " " + q : " " + q + " ") >= 0) return r; } return null; }
  function titre(s) { return String(s || "").replace(/^\s*(\|[^|]{1,8}\||\[[^\]]{1,10}\]|[A-Z]{2,4}\s*[-:|]\s+)/, "").replace(/\b(4k|uhd|fhd|hd|sd|hdr|multi|vostfr|vff|vf|vo|truefrench|french|1080p|720p|2160p|x264|x265|hevc)\b/gi, "").replace(/\(\s*(19|20)\d\d\s*\)/g, "").replace(/\bS\d+\s*E\d+.*$/, "").replace(/[\[\]|]/g, " ").replace(/\s+/g, " ").trim(); }
  function ageFr(s) { s = String(s == null ? "" : s).trim().toUpperCase().replace(/-|\+|ANS/g, "").trim(); if (!s || s === "NR") return -1; if (/^(U|TP|T|0|ALL|TOUS.*)$/.test(s)) return 0; s = s.replace(/[^0-9]/g, ""); return /^(10|12|16|18)$/.test(s) ? +s : -1; }
  function ageAu(s) { s = String(s == null ? "" : s).trim().toUpperCase(); if (!s || /^(0|N\/A|NR|NOT RATED|UNRATED)$/.test(s)) return -1; if (/NC-?17|XXX/.test(s) || s === "X") return 18; if (/TV-MA/.test(s) || /^(R|R .*|R-RATED|RATED R)$/.test(s)) return 17; if (/PG-?13/.test(s)) return 13; if (/TV-14/.test(s)) return 14; if (s === "PG" || /TV-PG/.test(s)) return 10; if (s === "G" || /TV-G|TV-Y/.test(s)) return 0; var m = s.match(/\d{1,2}/); return m && +m[0] <= 21 ? +m[0] : -1; }
  function Res() { return { lv: [0, 0, 0, 0, 0], age: -1, ageTxt: "", ageLbl: "", ageSrc: "", genres: "", why: [], src: [], off: false, est: false, kid: false, info: false }; }
  function up(r, i, n, t) { if (n > r.lv[i]) r.lv[i] = n; if (t && r.why.indexOf(t) < 0 && r.why.length < 8) r.why.push(t); }
  function src(r, s) { if (r.src.indexOf(s) < 0) r.src.push(s); }
  function age(r, a, t, s, n) { if (a < 0) return; var c = r.age < 0 ? 0 : r.off ? /^-|^TP$/.test(r.ageLbl) ? 3 : 2 : 1; if (n < c || n === c && a <= r.age) return; r.age = a; r.ageTxt = t; r.ageSrc = s; r.off = n >= 2; r.ageLbl = n === 3 ? a <= 0 ? "TP" : "-" + a : t; }
  function sortie(r) { return { fam: FAM.map(function (k, i) { return { k: k, n: NOM[i], lv: r.lv[i] }; }), age: r.age, ageTxt: r.ageTxt, ageLbl: r.ageLbl, ageSrc: r.ageSrc, off: r.off, est: r.est, kid: r.kid, ver: 3, genres: r.genres, info: r.info, why: r.why, src: r.src }; }
  function estime(r, t, g, live) {
    var a = -1, m = "";
    if (r.lv[0] === 2) { a = 18; m = "contenu adulte"; }
    else if (hit(t, ["horreur", "horror", "epouvante", "gore", "slasher"]) || r.lv[1] === 2) { a = 16; m = "horreur / violence"; }
    else if (r.lv[0] === 1 || r.lv[4] || r.lv[3] || r.lv[2] === 2 || hit(t, ["thriller", "crime", "policier", "guerre", "war", "gangster*", "mafia*", "psychologique"])) { a = 12; m = "genre ou thème"; }
    else if (hit(t, ["animation", "anime", "dessin anime", "dessins animes", "famille", "family", "familial", "enfant*", "kids", "jeunesse", "junior", "cartoon*", "disney", "pixar", "dreamworks", "gulli", "tiji", "piwi", "nickelodeon", "boomerang"]) || hit(g, ["enfant*", "kids", "jeunesse", "junior", "dessin*", "cartoon*"])) { a = 0; m = "programme familial"; }
    else if (r.lv[1] === 1 || hit(t, ["action", "aventure", "adventure", "science fiction", "fantastique", "fantasy", "western", "super heros", "superhero*"])) { a = 10; m = "action / aventure"; }
    else if (hit(t, ["comedie", "comedy", "documentaire", "documentary", "romance", "musique", "music", "sport*", "cuisine", "voyage*", "nature", "animalier", "jeu", "jeux", "meteo", "journal", "info", "infos", "news", "magazine", "telerealite"]) || live && hit(g, ["info*", "news", "sport*", "docu*", "music*", "musique", "generaliste*"])) { a = 0; m = "genre tous publics"; }
    if (a < 0) return; r.age = a; r.est = true; r.off = false; r.ageLbl = r.ageTxt = a ? "-" + a : "TP"; r.ageSrc = "estimation (" + m + ")"; r.why.push("Âge estimé " + r.ageLbl + " (" + m + ") — pas de classification officielle trouvée");
  }
  function cle(it) { return it.sr || it.u || ""; }
  function encache(it) { var m = MEM[cle(it)]; return m && Date.now() - m.t < (/\/live\//.test(it.u) ? 6e5 : 864e5) ? m.r : null; }
  function tcle() { return String(SP.tmdb || "").trim(); }
  function tget(p) { var k = tcle(); return json("https://api.themoviedb.org/3" + p + (p.indexOf("?") < 0 ? "?" : "&") + "api_key=" + encodeURIComponent(k)); }
  function tid(t, y, tv, tm) {
    tm = String(tm || "").replace(/[^0-9]/g, ""); if (tm) return Promise.resolve(tm); t = titre(t); if (!t) return Promise.resolve("");
    var b = "/search/" + (tv ? "tv" : "movie") + "?language=fr-FR&include_adult=false&query=" + encodeURIComponent(t), a = String(y || "").length === 4 ? b + (tv ? "&first_air_date_year=" : "&year=") + y : b, p = function (o) { return (o.results || [])[0]; };
    return tget(a).then(p).then(function (x) { return x || a === b ? x : tget(b).then(p); }).then(function (x) { return x ? String(x.id) : ""; });
  }
  function tmdb(r, tv, id, t, y) {
    return tid(t, y, tv, id).then(function (i) {
      if (!i) return; return tget("/" + (tv ? "tv" : "movie") + "/" + i + "?language=fr-FR&append_to_response=" + (tv ? "content_ratings" : "release_dates") + ",keywords").then(function (o) {
        src(r, "TMDB"); r.info = true; if (o.adult) up(r, 0, 2, "Classé « adulte » sur TMDB"); if ((o.genres || []).length) r.genres = o.genres.map(function (g) { return g.name; }).join(", ");
        var C = {}; (((tv ? o.content_ratings : o.release_dates) || {}).results || []).forEach(function (x) { if (tv) C[x.iso_3166_1] = x.rating || ""; else { var D = (x.release_dates || []).filter(function (d) { return String(d.certification || "").trim(); }), d = D.filter(function (d) { return d.type === 3; })[0] || D[D.length - 1]; C[x.iso_3166_1] = d ? d.certification.trim() : ""; } });
        age(r, ageFr(C.FR), C.FR, "France (" + (tv ? "CSA/Arcom" : "CNC") + "), via TMDB", 3); if (ageAu(C.US) >= 0) { age(r, ageAu(C.US), C.US + " (US)", "États-Unis (MPA), via TMDB", 2); r.why.push("États-Unis : " + C.US); } age(r, ageAu(C.DE), "FSK " + C.DE, "Allemagne (FSK), via TMDB", 2);
        var M = {}; ((o.keywords || {})[tv ? "results" : "keywords"] || []).forEach(function (k) { M[String(k.name).toLowerCase()] = 1; });
        KW.forEach(function (F, i) { F.forEach(function (L, n) { var m = L.filter(function (k) { return M[k]; })[0]; if (m) up(r, i, 2 - n, "Mot-clé TMDB : « " + m + " »"); }); });
      });
    });
  }
  function analyse(it, epg) {
    var c = encache(it); if (c) return Promise.resolve(c);
    var r = Res(), u = String(it.u || ""), live = /\/live\//.test(u) || !!epg && !/\/(movie|series)\//.test(u), serie = !!it.sr || u.indexOf("xseries:") === 0, txt = [it.n, it.p, it.sn].join(" "), g = String(it.g || ""), ge = String(it.ge || ""), an = String(it.y || ""), tm = "", m = u.match(/^(https?:\/\/[^/]+)\/(movie|series)\/([^/]+)\/([^/]+)\/(\d+)\./), api = it.xapi || (m ? m[1] + "/player_api.php?username=" + m[3] + "&password=" + m[4] + "&action=" : ""), sid = u.indexOf("xseries:") === 0 ? u.slice(u.lastIndexOf(":") + 1) : String(it.sr || "").indexOf("xseries:") === 0 ? it.sr.slice(it.sr.lastIndexOf(":") + 1) : "", vid = m && m[2] === "movie" ? m[5] : it.vid || "";
    var f = api && sid ? json(api + "get_series_info&series_id=" + sid).then(function (o) { return o.info; }) : api && vid ? json(api + "get_vod_info&vod_id=" + vid).then(function (o) { var i = o.info; if (i && !i.tmdb_id && o.movie_data) i.tmdb_id = o.movie_data.tmdb_id; return i; }) : Promise.resolve(null);
    return f.catch(function () { return null; }).then(function (i) {
      if (!i || Array.isArray(i)) return; r.info = true; src(r, "Fiche du fournisseur"); if (i.genre) ge = String(i.genre); txt += " " + [i.plot || i.description || "", i.name || "", i.o_name || ""].join(" "); tm = String(i.tmdb_id || i.tmdb || "").replace(/[^0-9]/g, ""); if (!an) an = String(i.releasedate || i.releaseDate || i.year || "").slice(0, 4);
      ["age", "mpaa_rating", "certification", "rating_mpaa", "parental_rating", "content_rating", "classification"].forEach(function (k) { var v = String(i[k] || "").trim(), a = ageAu(v); if (a < 0) a = ageFr(v); if (v) age(r, a, v, "fiche du fournisseur", 1); });
      if (i.adult === true || i.adult === "true" || i.adult === "1") up(r, 0, 2, "Marqué « adulte » par le fournisseur");
    }).then(function () { return live || !tcle() ? null : tmdb(r, serie, tm, !serie && it.sn ? it.sn : it.n || "", an).catch(function () {}); })
      .then(function () { return live && epg ? tire("epg", { s: epg }).then(JSON.parse).then(function (L) { var n = Date.now(), p = L.filter(function (p) { return p.s <= n && p.e > n; })[0]; if (!p) return; if (!ge) ge = p.c || ""; txt += " " + [p.t, p.d, p.c].join(" "); src(r, "Guide TV (programme en cours)"); r.why.push("En ce moment : " + p.t); if (p.ra) { if (ageFr(p.ra) >= 0) age(r, ageFr(p.ra), p.ra, "signalétique CSA/Arcom (guide TV)", 3); else age(r, ageAu(p.ra), p.ra, "guide TV", 2); } }).catch(function () {}) : null; })
      .then(function () {
        if (!r.genres) r.genres = ge; var t = norm(txt + " " + ge), G = norm(g), E = norm(ge + " " + r.genres), i, h;
        if (hit(G, TXT[0][0]) || hit(G, ["adult", "adults", "adulte", "adultes", "xxx"])) up(r, 0, 2, "Catégorie « " + g + " »");
        r.kid = !!(hit(G, KID) || hit(E, ["animation", "familial", "famille", "family", "enfant*", "kids", "jeunesse"]));
        if (hit(E, ["horreur", "horror", "epouvante"])) { up(r, 3, 2, "Genre : horreur"); up(r, 1, 1); } if (hit(E, ["thriller"])) up(r, 3, 1); if (hit(E, ["guerre", "war", "crime", "action", "western"])) up(r, 1, 1, "Genre : " + (r.genres || ge));
        for (i = 0; i < 5; i++) { if (r.kid && i === 0) continue; if (r.lv[i] < 2 && (h = hit(t, TXT[i][0]))) up(r, i, i === 0 || i === 4 || i === 2 ? 2 : 1, "Titre / résumé : « " + h + " »"); else if (r.lv[i] < 1 && (h = hit(t, TXT[i][1]))) up(r, i, 1, "Titre / résumé : « " + h + " »"); }
        if (r.lv[1] < 2 && r.age >= 16 && hit(t, TXT[1][0])) up(r, 1, 2); if (r.age >= 18) { up(r, 0, 1); up(r, 1, 1); } else if (r.age >= 16) up(r, 1, 1);
        if (r.age >= 0) r.why.unshift((r.off ? "Classification officielle " : "Âge indiqué ") + (r.ageLbl || r.ageTxt) + " — " + r.ageSrc);
        if (r.lv[0] === 2 && r.age < 18 && !r.off) { r.age = 18; r.ageLbl = "-18"; r.ageTxt = "adulte"; r.ageSrc = "contenu adulte repéré"; }
        if (live && r.src.indexOf("Guide TV (programme en cours)") < 0) r.why.push("Chaîne sans guide : analyse du nom et du groupe seulement"); if (r.age < 0) estime(r, t + " " + E, G, live); src(r, "Mots repérés");
        var k = Object.keys(MEM); if (k.length > 400) k.slice(0, 200).forEach(function (x) { delete MEM[x]; }); MEM[cle(it)] = { t: Date.now(), r: r }; return r;
      });
  }
  /* profil enfant ou ado : ce qu'il a le droit de regarder. Rend "" si c'est permis, sinon la raison. */
  function refus(r) { var m = parseInt(U.profMax == null ? "18" : U.profMax, 10); if (isNaN(m)) m = 18; if (m >= 18) return ""; if (!r) return "contenu impossible à vérifier"; if (r.age > m) return "réservé aux plus de " + (r.age >= 18 ? 18 : r.age) + " ans"; if (r.lv[0] >= 2) return "contenu sexuel repéré"; if (r.age < 0 && m <= 10 && !r.kid) return "âge inconnu"; return ""; }
  function restreint() { var m = parseInt(U.profMax, 10); return !isNaN(m) && m < 18; }
  function permis(it, epg) { if (!restreint()) return Promise.resolve(""); var f = 0; return Promise.race([analyse(it, epg).then(refus), new Promise(function (ok) { setTimeout(function () { ok("contenu impossible à vérifier"); }, 15000); })]).catch(function () { return "contenu impossible à vérifier"; }); }

  /* ---- code des parents ---- */
  function hach(s, v) { return hexa(sha(octets(s + ":" + v))); }
  window.__tvosCode = function (v) { if (!v) { delete SP.pinH; delete SP.pinS; } else if (!/^\d{4,8}$/.test(v)) return "0"; else { SP.pinS = hexa(crypto.getRandomValues(new Uint8Array(8))); SP.pinH = hach(SP.pinS, v); SP.pinLen = v.length; } delete SP.pinFail; delete SP.pinLock; garde("sens", SP, 1); return "1"; };
  window.__tvosTmdb = function (v) { SP.tmdb = String(v || "").trim(); garde("sens", SP, 1); MEM = {}; FM = {}; if (!SP.tmdb) { dis("avis", "Clé TMDB retirée"); return window.onTmdbKey && onTmdbKey(0); } tget("/configuration").then(function () { dis("avis", "Clé TMDB acceptée"); window.onTmdbKey && onTmdbKey(1); }, function () { dis("avis", "Clé TMDB refusée"); window.onTmdbKey && onTmdbKey(-1); }); };
  window.__tvosEtat = function () { return JSON.stringify({ pin: !!SP.pinH, tmdb: !!tcle(), restreint: restreint() }); };

  /* ---- reprise ---- */
  function pf() { return U.profId ? "P:" + U.profId + "|" : ""; }
  function ami(k) { var p = pf(); return p ? k.indexOf(p) === 0 ? k.slice(p.length) : null : k.indexOf("P:") === 0 ? null : k; }
  function taille(o, n) { var k = Object.keys(o); if (k.length > n) k.slice(0, k.length - n).forEach(function (x) { delete o[x]; }); }

  /* ---- lecture : la page choisit, le natif lit ---- */
  var J = { L: [], i: 0, e: null, pos: -1, base: "" };
  function trouve(u) { try { var f = findLive(u); return f ? f.it : null; } catch (e) { return null; } }
  function guide(it) { if (it.e) return it.e; try { var x = trouve(it.u); if (x) return epgSpec(x) || ""; } catch (e) {} return ""; }
  function estDirect(it) { var u = it.u || ""; return !it.rs && !/timeshift|utc=|catchup/i.test(u) && (/\/live\//.test(u) || !!trouve(u) || !/\/(movie|series)\/|\.(mp4|mkv|avi|m4v|mov|webm)(\?|$)/i.test(u) && !!J.e); }
  function lance(i, sens) {
    var it = J.L[i]; if (!it) return; J.i = i; var n = ++J.n || (J.n = 1), dir = estDirect(it), sp = dir ? guide(it) : "";
    permis(it, sp).then(function (non) {
      if (n !== J.n) return;
      if (non) {
        if (sens && J.L.length > 1 && (J.saut = (J.saut || 0) + 1) < 25) return lance((i + sens + J.L.length) % J.L.length, sens);
        J.saut = 0; dis("refuse", non); if (sens) return; var h = Android.pinCheck(""); if (h === 2) return dis("avis", "Ce profil ne peut pas regarder ce titre : " + non);
        if (window.pinImage) pinImage(it, /18|16|sexuel/.test(non)); return pinAsk("Regarder « " + (it.n || "") + " » : " + non, function (ok) { if (ok) va(it, dir, sp); });
      }
      J.saut = 0; va(it, dir, sp);
    });
  }
  function va(it, dir, sp) {
    var v = String(RP[pf() + it.u] || "").split(","), pos = +v[0] || 0, dur = +v[1] || 0, x = trouve(it.u) || {}; if (dir || it.rl || dur && pos > dur * .95 || pos < 30000) pos = 0; J.it = it; J.pos = -1;
    dis("joue", { u: it.u, a: it.a || [], n: it.n || J.t || "", no: it.no || 0, logo: x.logo || it.logo || "", dir: dir, av: +(U.liveSec || 60), pos: pos, nb: J.L.length, i: J.i, rep: !!it.rs || /timeshift|utc=|catchup/i.test(it.u), rs: it.rs || 0, re: it.re || 0, ro: it.ro || 0, rd: it.rd || 0 });
    if (sp) tire("epg", { s: sp }).then(function (b) { if (J.it !== it) return; var n = Date.now(), L = JSON.parse(b).filter(function (p) { return p.e > n; }); dis("programme", it.u, L.slice(0, 2)); }).catch(function () {});
  }
  /* le lecteur natif raconte ce qui se passe */
  window.__lecteur = function (q, a, b) {
    var it = J.it; if (q === "zap") return lance((J.i + a + J.L.length) % J.L.length, a);
    if (q === "pos") { J.pos = a; if (it && !estDirect(it) && b > 60000 && a > 0) { var k = pf() + it.u; if (a > b * .95) { delete RP[k]; VU[k] = Date.now(); taille(VU, 1500); garde("vu", VU, 1500); } else { delete RP[k]; RP[k] = Math.round(a) + "," + Math.round(b) + "," + Date.now(); taille(RP, 400); } garde("reprise", RP, 1500); } return; }
    if (q === "fin") { if (it && J.i + 1 < J.L.length && (it.rs || /\/series\//.test(it.u) || it.sn)) return lance(J.i + 1, 0); return dis("ferme"); }
    if (q === "sources") return;
    if (q === "ferme") { J.it = null; J.pos = -1; J.n++; setTimeout(synchro, 1200); return; }
  };
  var IM = { pousse: function (j) { dis("pousse", j); }, position: function () { return Math.round(J.pos); }, ferme: function () { dis("fiche", ""); },
    joue: function (u, t, l) { try { J.L = JSON.parse(l); } catch (e) { J.L = [{ n: t, u: u }]; } J.t = t; lance(0, 0); },
    direct: function (c) { var i = -1, z = trouve(c); if (z) { J.L = [lite(z)]; J.e = J.e || {}; i = 0; } else J.L.forEach(function (x, n) { if (x.u === c) i = n; }); if (i >= 0) lance(i, 0); } };
  IM.film = function (j) { dis("film", j); };
  /* application 1.6 : l'onglet Film de la fiche agit sur la lecture */
  if (T.bt >= 9) { IM.va = function (ms) { dis("moment", ms); }; IM.resultat = function () { dis("resultat"); }; IM.ruban = function () { dis("ruban"); }; }
  window.INFOM = IM;
  /* le film du match d'une rediffusion ; rediffusion reprise plus loin : la place dans le programme reste juste */
  window.__filmTv = function () { return !J.it || !window.__film ? 0 : J.it.rs ? __film(J.it) : estDirect(J.it) && window.__filmCale ? __film({ u: J.it.u, vif: 1 }) : 0; };
  /* bouton rouge ou vert dans le lecteur : la page de la fiche, ou rien si la chaîne n'est pas concernée */
  window.__fiche = function (vert) { var M = vert ? window.__tm : window.__mi, u = J.it && J.it.u; if (!M || !u) return ""; try { if (!vert && String(M.sport(u)) !== "1") return ""; return M.page() || ""; } catch (e) { return ""; } };
  window.__ficheOuvre = function (vert) { var M = vert ? window.__tm : window.__mi; try { return String(vert ? M.loge(J.it.u) : M.ouvre(J.it.u)); } catch (e) { return "0"; } };

  /* ---- fiches de films et d'acteurs ---- */
  function fd(id, p) { p.then(function (o) { window.onFicheData && onFicheData(id, o); }, function () { window.onFicheData && onFicheData(id, { err: true }); }); }
  function an4(o) { return String(o.release_date || o.first_air_date || "").slice(0, 4); }
  function wiki(q) { return json("https://query.wikidata.org/sparql?format=json&query=" + encodeURIComponent(q)).then(function (o) { return o.results.bindings; }); }
  function memo(k, f) { return FM[k] ? Promise.resolve(FM[k]) : f().then(function (o) { return FM[k] = o; }); }
  function fiche(q) {
    if (!tcle()) return Promise.resolve({ nokey: true }); var tv = !!q.s;
    return memo("f|" + JSON.stringify(q), function () { return tid(q.t, q.y, tv, q.tm).then(function (id) {
      if (!id) return { none: true };
      return tget("/" + (tv ? "tv" : "movie") + "/" + id + "?language=fr-FR&append_to_response=" + (tv ? "aggregate_credits" : "credits") + ",recommendations,similar").then(function (o) {
        var C = (tv ? o.aggregate_credits : o.credits) || {}, d = (C.crew || []).filter(function (x) { return x.job === "Director"; })[0], R = [];
        ["recommendations", "similar"].forEach(function (k) { ((o[k] || {}).results || []).forEach(function (x) { R.push({ t: x[tv ? "name" : "title"] || "", o: x[tv ? "original_name" : "original_title"] || "", y: an4(x), k: k === "similar" ? "s" : "r" }); }); });
        var f = { id: id, tv: tv, bd: o.backdrop_path || "", po: o.poster_path || "", ov: o.overview || "", tg: o.tagline || "", cast: (C.cast || []).slice(0, 16).map(function (x) { return { n: x.name, c: tv && (x.roles || [])[0] ? x.roles[0].character : x.character || "", p: x.profile_path || "", id: x.id }; }), dir: tv && (o.created_by || [])[0] ? o.created_by[0].name : d ? d.name : "", rec: R }, b = o.belongs_to_collection;
        return !b ? f : tget("/collection/" + b.id + "?language=fr-FR").then(function (c) { f.saga = (c.parts || []).filter(function (x) { return String(x.id) !== id; }).map(function (x) { return { t: x.title, o: x.original_title, y: an4(x) }; }); f.sagaN = b.name; return f; }, function () { return f; });
      }); }); });
  }
  function personne(id) {
    if (!tcle()) return Promise.resolve({ nokey: true }); id = String(id).replace(/[^0-9]/g, "");
    return memo("p|" + id, function () { return tget("/person/" + id + "?language=fr-FR&append_to_response=combined_credits").then(function (o) { return o.biography ? o : tget("/person/" + id + "?language=en-US").then(function (e) { o.biography = e.biography; return o; }, function () { return o; }); }).then(function (o) {
      var c = o.combined_credits || {}, b = o.biography || "", f = function (r) { return function (x) { var tv = x.media_type === "tv"; return { t: x[tv ? "name" : "title"] || "", o: x[tv ? "original_name" : "original_title"] || "", y: an4(x), ch: r || x.character || "", tv: tv }; }; };
      return { n: o.name, bio: b.length > 600 ? b.slice(0, 600).replace(/\s+\S*$/, "") + "…" : b, b: o.birthday || "", d: o.deathday || "", pl: o.place_of_birth || "", dep: o.known_for_department || "", p: o.profile_path || "", g: o.gender || 0, cr: (c.cast || []).map(f("")).concat((c.crew || []).filter(function (x) { return x.job === "Director"; }).map(f("Réalisation"))) }; }); });
  }
  function acteur(n) {
    n = String(n || "").trim(); if (n.length < 3) return Promise.resolve({});
    return memo("a|" + n.toLowerCase(), function () {
      if (tcle()) return tget("/search/person?language=fr-FR&include_adult=false&query=" + encodeURIComponent(n)).then(function (o) { var L = o.results || [], x = L.filter(function (y) { return y.known_for_department === "Acting"; })[0] || L[0]; return x ? personne(x.id).then(function (p) { p = JSON.parse(JSON.stringify(p)); p.src = "TMDB"; p.id = x.id; return p; }) : {}; });
      return wiki('SELECT ?p ?ord ?pl ?img ?fl ?fe ?d ?tv WHERE { SERVICE wikibase:mwapi { bd:serviceParam wikibase:api "EntitySearch"; wikibase:endpoint "www.wikidata.org"; mwapi:search "' + n.replace(/[\\"]/g, " ") + '"; mwapi:language "fr"; mwapi:limit "5". ?p wikibase:apiOutputItem mwapi:item. ?ord wikibase:apiOrdinal true. } ?p wdt:P31 wd:Q5 . ?f wdt:P161 ?p . OPTIONAL { ?f rdfs:label ?fl FILTER(lang(?fl)="fr") } OPTIONAL { ?f rdfs:label ?fe FILTER(lang(?fe)="en") } OPTIONAL { ?f wdt:P577 ?d } OPTIONAL { ?p wdt:P18 ?img } OPTIONAL { ?p rdfs:label ?pl FILTER(lang(?pl)="fr") } BIND(EXISTS { ?f wdt:P31/wdt:P279* wd:Q5398426 } AS ?tv) } ORDER BY ?ord LIMIT 800').then(function (B) {
        if (!B.length) return {}; var v = function (x, k) { return x[k] ? x[k].value : ""; }, id = v(B[0], "p"), vu = {}, C = [];
        B.forEach(function (x) { if (v(x, "p") !== id) return; var a = v(x, "fl"), b = v(x, "fe"); if (!(a + b) || vu[a + "|" + b]) return; vu[a + "|" + b] = 1; C.push({ t: a || b, o: b, y: v(x, "d").slice(0, 4), tv: v(x, "tv") === "true" }); });
        return { n: v(B[0], "pl") || n, img: v(B[0], "img") ? v(B[0], "img").replace("http://", "https://") + "?width=240" : "", cr: C, src: "Wikidata" }; });
    });
  }
  function photos(L) {
    var o = {}, q = []; L.slice(0, 20).forEach(function (n) { n = String(n).trim(); if (!n) return; var m = FM["ph|" + n]; if (m === undefined) q.push(n); else if (m) o[n] = m; }); if (!q.length) return Promise.resolve(o);
    return wiki("SELECT ?l ?img WHERE { VALUES ?l {" + q.map(function (n) { n = n.replace(/[\\"]/g, ""); return ' "' + n + '"@fr "' + n + '"@en'; }).join("") + " } ?p rdfs:label ?l ; wdt:P31 wd:Q5 ; wdt:P18 ?img . ?p wdt:P106 ?o . VALUES ?o { wd:Q33999 wd:Q10800557 wd:Q2405480 wd:Q10798782 wd:Q2259451 wd:Q2526255 wd:Q3282637 wd:Q28389 wd:Q245068 wd:Q177220 } }").then(function (B) {
      B.forEach(function (x) { var n = x.l.value; if (!o[n]) FM["ph|" + n] = o[n] = x.img.value.replace("http://", "https://") + "?width=240"; }); q.forEach(function (n) { if (!o[n]) FM["ph|" + n] = ""; }); return o; });
  }

  function vide() {} function faux() { return false; }
  window.Android = {
    fetch: function (u, id) { rend(id, net(u)); }, probe: function (u, id) { tire("sonde", { u: u }).then(JSON.parse).catch(function () { return { ok: false, why: "pas de réponse" }; }).then(function (r) { window.__cb(id, r); }); },
    epg: function (s, id) { rend(id, tire("epg", { s: s })); }, epgChannels: function (u, id) { rend(id, tire("chaines", { u: u })); },
    giChannels: function (id) { rend(id, tire("gi", { q: "ch" })); }, giProgs: function (j, id) { rend(id, tire("gi", { q: "prog", ids: j })); }, giPast: function (j, id) { rend(id, tire("gi", { q: j.indexOf("#sport") >= 0 ? "sport" : "passe", ids: j })); }, giTones: function (j, id) { rend(id, tire("tons", { l: j })); },
    tint: function (u, id) { tire("teinte", { u: u }).catch(function () { return ""; }).then(function (c) { window.onTint && onTint(id, c); }); },
    cacheSave: function (k, j) { CA[k] = Date.now(); dis("cache", k, j); }, cacheLoad: function (k) { return CA[k] ? demande("cache", k) : ""; }, cacheAge: function (k) { return CA[k] ? Date.now() - CA[k] : -1; }, cacheDrop: function (k) { delete CA[k]; dis("oublie", k); }, cacheInfo: function () { return demande("place") || "{}"; },
    uiPref: function (k) { return typeof U[k] === "boolean" ? U[k] ? "1" : "0" : ""; }, uiSet: function (k, v) { U[k] = !!v; garde("ui", U); }, uiSetS: function (k, v) { U[k] = String(v); garde("ui", U); }, uiStr: function (k) { return typeof U[k] === "string" ? U[k] : ""; },
    resumeAll: function () { var o = {}; for (var k in RP) { var a = ami(k), v = RP[k].split(","); if (a != null && +v[1] > 0) o[a] = Math.round(v[0] * 100 / v[1]); } return JSON.stringify(o); }, resumeClear: function (u) { delete RP[pf() + u]; synOte("p", pf() + u); garde("reprise", RP); }, doneAll: function () { var o = {}; for (var k in VU) { var a = ami(k); if (a != null) o[a] = 1; } return JSON.stringify(o); },
    sens: function (j, id) { var it = JSON.parse(j); analyse(it, it.e).then(sortie).catch(function () { return null; }).then(function (r) { window.onSens && onSens(id, r); }); }, sensCached: function (j) { try { var r = encache(JSON.parse(j)); return r ? JSON.stringify(sortie(r)) : ""; } catch (e) { return ""; } },
    pinLen: function () { return SP.pinLen || 4; },
    pinCheck: function (v) { if (!SP.pinH) return 2; if (!v) return 0; var n = Date.now(); if (SP.pinLock > n) return -Math.max(1, Math.floor((SP.pinLock - n) / 1000)); if (hach(SP.pinS, v) === SP.pinH) { delete SP.pinFail; garde("sens", SP); return 1; } SP.pinFail = (SP.pinFail || 0) + 1; var b = SP.pinFail >= 5; if (b) { SP.pinLock = n + 60000; SP.pinFail = 0; } garde("sens", SP, 1); return b ? -60 : 0; },
    tmdbFiche: function (j, id) { fd(id, fiche(JSON.parse(j))); }, tmdbPerson: function (p, id) { fd(id, personne(p)); }, actorSearch: function (n, id) { fd(id, acteur(n)); }, castPhotos: function (j, id) { fd(id, photos(JSON.parse(j)).catch(function () { return {}; })); },
    play: function (u, t, l, i, e) { var n = Date.now(); if (u === J.du && n - J.dt < 1500) return; J.du = u; J.dt = n; try { J.L = JSON.parse(l); } catch (x) { J.L = []; } if (!J.L.length) J.L = [{ n: t, u: u }]; if (!J.L[i]) i = 0; try { J.e = e ? JSON.parse(e) : null; } catch (x) { J.e = null; } J.t = t; lance(i, 0); },
    playExternal: function (u) { Android.play(u, "Lecture", "[]", 0, ""); }, preview: function (u, x, y, w, h) { if (U.pvAuto === false) return window.onPreviewState && onPreviewState("off"); dis("apercu", u, x, y, w, h, innerWidth); }, stopPreview: function () { dis("apercu", ""); },
    kbdWant: vide, toast: function (m) { dis("avis", m); }, alertAt: function (t, q) { var d = q - Date.now(); if (d >= 0 && d < 6048e5) setTimeout(function () { dis("avis", t); }, Math.min(d, 2147483000)); },
    openYoutube: function (id) { dis("youtube", id); }, trailerFind: function (j, id) { setTimeout(function () { window.onTrailerFound && onTrailerFound(id, ""); }, 0); }, trailerShow: vide, trailerMode: vide, trailerCmd: vide, trailerClose: vide, trailerQ: vide,
    pin: function () { return "ok-local"; }, pinMeta: vide, unpin: vide, pins: function () { return "[]"; }, homeApp: function () { return "Apple TV"; }, saveIndex: vide, numDone: vide, forget: vide, learnKey: function () { window.onKeyLearned && onKeyLearned(null, null); dis("avis", "Les touches de la télécommande Apple sont fixes"); }, resetKeys: vide,
    keyMap: function () { return JSON.stringify({ guide: ["Vert"], menu: ["Lecture/Pause"], audio: ["Lecture/Pause maintenu"], subs: ["Lecture/Pause maintenu"], info: ["Rouge"] }); }, installed: faux, launchApp: faux, freshStart: function () { var f = T.neuf; T.neuf = false; return !!f; },
    decoders: function () { return '[{"name":"Apple VideoToolbox","type":"video/hevc","maxW":4096,"maxH":2304,"uhd":true,"uhd60":true},{"name":"Apple VideoToolbox","type":"video/avc","maxW":4096,"maxH":2304,"uhd":true,"uhd60":true}]'; },
    imgOn: vide, imgClear: vide, imgStats: function () { return "{}"; }, crashLog: function () { return T.journal || ""; }, crashClear: function () { T.journal = ""; dis("range", "journal", '""'); }, repairNow: function (q) { dis("repare", q); return "ok"; },
    prefFr: function () { return U.prefFr !== false; }, setPrefFr: function (v) { Android.uiSet("prefFr", v); }, srcStats: function () { return "{}"; }, tvStatus: function () { return '{"configured":false,"count":0,"sync":0,"epg":0,"epgN":0}'; }, tvSync: function (id) { window.__cb(id, { ok: false, error: "Rubrique propre à Android TV" }); }, tvGuide: function (id) { window.__cb(id, { ok: false, error: "Rubrique propre à Android TV" }); },
    updStatus: function () { return JSON.stringify({ state: "ok", cur: T.version, latest: T.version, auto: true, checkedAt: Date.now() }); }, updCheck: function () { MJ.t = 0; if (MJ.ui && MJ.ui.n > UI_N) { MJ.lance = Date.now(); setTimeout(function () { if (mjLa()) showMaj(); }, 46000); } dis("maj"); }, updInstall: vide, updAuto: vide, updJust: function () { return ""; },
    remoteAddr: function () { return demande("tel") || "Indisponible sans Wi-Fi"; }, remotePsk: function () { return ""; }, setRemotePsk: vide
  };

  /* ---- touches ---- */
  var KC = { ArrowLeft: 37, ArrowUp: 38, ArrowRight: 39, ArrowDown: 40 };
  window.__touche = function (k, rep) {
    ["keydown", "keyup"].forEach(function (t) { if (t === "keyup" && rep) return; var e = new KeyboardEvent(t, { key: k, code: k, bubbles: true, cancelable: true, repeat: !!rep }); ["keyCode", "which"].forEach(function (p) { try { Object.defineProperty(e, p, { get: function () { return KC[k]; } }); } catch (x) {} }); (document.activeElement || document.body).dispatchEvent(e); });
  };
  function champ() { var f = null; try { f = focused; } catch (e) {} var a = document.activeElement, r = [f, a].filter(function (x) { return x && (x.tagName === "TEXTAREA" || x.tagName === "INPUT" && !/^(checkbox|radio|range|button|submit|file|color)$/.test(x.type)) && x.offsetParent; })[0]; return r || null; }
  window.__ok = function () { var c = champ(); if (c) { var l = c.closest && c.closest(".fld"); l = l && l.querySelector("label"); window.__champ = c; return dis("clavier", l && l.textContent || c.placeholder || "Texte", c.value || "", c.type === "password"); } window.onTvOk && onTvOk(); };
  window.__texte = function (t) { var c = window.__champ; if (!c || !document.body.contains(c)) return window.onRemoteText && onRemoteText(t, true); c.focus(); c.value = t; c.dispatchEvent(new Event("input", { bubbles: true })); var e = new KeyboardEvent("keydown", { key: "Enter", bubbles: true, cancelable: true }); Object.defineProperty(e, "keyCode", { get: function () { return 13; } }); c.dispatchEvent(e); };

  /* ---- bouton Menu : les options de la page affichée. Rend "" si une fenêtre est ouverte : Menu sert alors de retour. ---- */
  var OP = [];
  function racine() { var e = document.elementFromPoint(100, 18); if (!e || !e.closest("#topbar")) return false; try { if (PIN.on || anyOverlay()) return false; } catch (x) {} return true; }
  function favori(it) { if (isFav(it.u)) favs = favs.filter(function (f) { return f.u !== it.u; }); else favs.push({ n: it.n, u: it.u, logo: it.logo, kind: isLive(it) ? "live" : it.kind || "vod", cat: activeId, sid: it.sid, tid: it.tid }); S(pk("favs"), favs); toast(isFav(it.u) ? "Ajouté aux favoris" : "Retiré des favoris"); refresh(); }
  var IC = [[/^tous les groupes|^catégories/i, "square.grid.2x2"], [/guide/i, "calendar"], [/favoris|épinglées/i, "star"], [/affichage/i, "rectangle.3.group"], [/^trier/i, "arrow.up.arrow.down"], [/préférences/i, "slider.horizontal.3"], [/combattants/i, "figure.boxing"], [/vus|continuer/i, "clock"], [/ma liste/i, "bookmark"], [/nouve/i, "sparkles"], [/sport|foot|tennis|boxe|mma|ufc/i, "trophy"]];
  function icone(n) { for (var i = 0; i < IC.length; i++) if (IC[i][0].test(n)) return IC[i][1]; return "circle.grid.2x1"; }
  window.__options = function () {
    if (!racine()) return ""; OP = []; var L = [], G = 0, vu = {}, f = null, m = null;
    function met(n, ic, fait, on) { n = String(n || "").replace(/\s+/g, " ").trim(); if (!n || vu[n]) return; vu[n] = 1; L.push({ n: n, ic: ic, g: G, on: !!on }); OP.push(fait); }
    var page = cur === "catalogs" && document.getElementById("rxV") ? "replay" : cur, bar = document.querySelector("#topbar .axTab.on"), titre = page === "catalogs" ? "Réglages" : page === "replay" ? "Replay" : bar ? bar.textContent.trim() : "AND TV";
    /* 1. le titre ou la chaîne sélectionnés */
    try { f = focused; m = f && f.offsetParent && itemOf(f); } catch (e) {}
    if (m) { var it = m.it, live = isLive(it); titre += " · " + nm(it); met(live ? "Regarder" : isSerU(it.u) ? "Ouvrir la série" : "Lire", "play.fill", function () { activate(f); }); met(live ? "Programme de la chaîne" : "Fiche", live ? "list.bullet.rectangle" : "info.circle", function () { setFocus(f); onTvAction("info"); }); met(isFav(it.u) ? "Retirer des favoris" : "Mettre en favori", isFav(it.u) ? "star.slash" : "star", function () { favori(it); }); met("Plus d'options", "ellipsis.circle", function () { setFocus(f); openQuick(); }); G++; }
    /* 2. les choix de la page : outils d'abord, puis filtres */
    var P = [].filter.call(document.querySelectorAll(page === "catalogs" ? "#setSide .sCat" : page === "replay" ? "#hb2 .h2i, #rxV .rxP, #rxV [data-rpx]" : "#hb2 .h2i"), function (e) { return e.offsetParent; });
    function pose(e) { var s = e.querySelector(page === "catalogs" ? "div" : "b, span"), n = s && s.firstChild && s.firstChild.nodeType === 3 ? s.firstChild.nodeValue : e.textContent; met(n, page === "catalogs" ? "gearshape" : icone(n), function () { var x = e; if (!document.body.contains(x)) { var k = e.dataset.h2; x = k != null && document.querySelector('#hb2 [data-h2="' + k + '"]'); } if (x) { setFocus(x); activate(x); } }, e.classList.contains("on") || e.classList.contains("sel")); }
    P.filter(function (e) { return e.classList.contains("cat") || e.closest(".hR"); }).forEach(pose); if (L.length && L[L.length - 1].g === G) G++;
    P.filter(function (e) { return !(e.classList.contains("cat") || e.closest(".hR")); }).slice(0, 14).forEach(pose); if (L.length && L[L.length - 1].g === G) G++;
    /* 3. partout */
    met("Grand menu", "rectangle.grid.1x2", grandMenu);
    met("Retour", "arrow.uturn.backward", function () { onTvBack(); });
    met("Rechercher", "magnifyingglass", function () { var e = document.getElementById("ytSearch"); if (e) activate(e); }); met("Guide TV", "calendar", function () { if (cur === "live") return onTvAction("guide"); var e = document.querySelector("#topbar [data-axgo=live]"); if (e) activate(e); else go("live"); setTimeout(function () { onTvAction("guide"); }, 1300); }); met("Profils", "person.crop.circle", function () { openProfiles(false); });
    if (page !== "catalogs") met("Réglages", "gearshape", function () { go("catalogs"); }); met("Réglages Apple TV", "appletv", function () { __reglages(); }); met("Quitter AND TV", "rectangle.portrait.and.arrow.right", function () { dis("quitte"); });
    return JSON.stringify({ t: titre, L: L });
  };
  /* 1.8 : « Que veux-tu regarder ? », comme sur la Sony */
  document.addEventListener("DOMContentLoaded", function () { var c = document.createElement("style"); c.textContent = "body.ncopen #ckBar .ck{visibility:hidden}"; document.head.appendChild(c); if (typeof ckNavHint === "function") { var h = ckNavHint; ckNavHint = function () { return String(h.apply(this, arguments) || "").replace(/[◀▶▲▼](?!\uFE0E)/g, "$&\uFE0E"); }; } });   // flèches en texte ; pas de touches de couleur sur cette télécommande
  function grandMenu() { try { if (typeof ncOpen !== "function" || ncOn) return false; stopPv(); onTvAction("nav"); return !!ncOn; } catch (e) { return false; } }
  /* bouton Menu : le curseur monte sur l'onglet de la page. "1" fait, "2" il y est déjà, "" une fenêtre est ouverte. Un deuxième appui ouvre le grand menu. */
  window.__haut = function () { if (!racine()) return ""; var f = null, t = document.querySelector("#topbar .axTab.on"); try { f = focused; } catch (e) {} if (f && f.closest && f.closest("#topbar")) return grandMenu() ? "1" : "2"; if (!t) t = document.querySelector('#topbar [data-axgo="' + (cur === "catalogs" && document.getElementById("rxV") ? "replay" : "home") + '"]'); if (!t || !t.offsetParent) return "2"; try { stopPv(); } catch (e) {} setFocus(t); return "1"; };
  window.__option = function (i) { var o = OP[i]; if (o) setTimeout(o, 30); };

  /* ---- télécommande du téléphone : ce que la page peut dire et faire. Réponse immédiate, en JSON. ---- */
  var EP = {}, LC = { k: "", L: [], O: [] };
  /* le téléphone reçoit tout le catalogue, sans filtre de profil ; ce qui se lance sur la télé passe toujours par le profil ouvert et son code */
  function NS() { return window.neutre ? neutre.src() : gsSrc(); }
  function nfav(u) { return window.neutre ? neutre.fav(u) : isFav(u); }
  function zapL(it) { var s = gsSrc(); return s && s.live.indexOf(it) >= 0 ? s.live : [it]; }
  function nmine(k, ici) { return window.neutre ? neutre.liste(k, ici) : ici; }
  function favTel(it) { if (!window.neutre || !neutre.prof()) return favori(it); neutre.bascule({ n: it.n, u: it.u, logo: it.logo, kind: isLive(it) ? "live" : it.kind || "vod", cat: activeId, sid: it.sid, tid: it.tid }); }
  function chaines() { var s = null; try { s = NS(); } catch (e) {} if (!s) return LC; var k = activeId + "|" + s.live.length + "|" + (typeof nmVer === "undefined" ? 0 : nmVer); if (LC.k !== k) { LC.k = k; LC.O = s.live; LC.L = s.live.map(function (it) { return [nm(it), typeof gnm === "function" && it.g ? gnm(it.g) : it.g || "", (typeof numOf === "function" ? numOf(it) : it.no) || 0, /^https?:/.test(it.logo || "") ? it.logo : "", nfav(it.u) ? 1 : 0]; }); } return LC; }
  function epgDe(it) { var u = it.u, n = Date.now(), x = EP[u]; if (!x || n - x.t > 3e5) { x = EP[u] = { t: n, L: x ? x.L : null }; var g = guide(it); if (g) tire("epg", { s: g }).then(function (b) { x.L = JSON.parse(b).filter(function (p) { return p.e > Date.now(); }).slice(0, 12).map(function (p) { return { s: p.s, e: p.e, t: p.t, d: String(p.d || "").slice(0, 900), c: p.c || "", i: /^https?:/.test(p.i || "") ? p.i : "" }; }); }, function () { x.L = []; }); else x.L = []; } return x.L; }
  /* guide France : photos et résumés, même quand le fournisseur ne donne que le titre */
  function giVeut(L) { if (typeof giWant !== "function") return; L = L.filter(function (it) { var x = EP[it.u]; if (!x || x.gt) return false; x.gt = Date.now(); return true; }); if (L.length) try { giWant(L); } catch (e) {} }
  function progsDe(it) { var L = epgDe(it), x = EP[it.u], G = []; giVeut([it]); try { G = typeof giFill === "function" ? giFill(it, []) || [] : []; } catch (e) {} if (!L) return null; var att = !G.length && typeof giWant === "function" && Date.now() - x.gt < 12000 && (typeof giRef !== "function" || !!giRef(it) || typeof GI === "undefined" || !GI.map);
    if (!L.length) return att ? null : G.slice(0, 12).map(function (g) { return { s: g.s, e: g.e, t: g.t, d: g.d || "", c: g.c || "", i: g.i || "" }; });
    return L.map(function (p) { var g = G.filter(function (g) { var c = Math.min(p.e, g.e) - Math.max(p.s, g.s); return c > 0 && (plat(g.t) === plat(p.t) || c > .6 * Math.max(p.e - p.s, g.e - g.s)); })[0]; return { s: p.s, e: p.e, t: p.t, d: p.d || g && g.d || "", c: p.c || g && g.c || "", i: p.i || g && /^https?:/.test(g.i || "") && g.i || "", att: att && !p.i ? 1 : 0 }; }); }
  /* image d'un programme : celle du guide, sinon TMDB (avec la clé), sinon TVmaze. Le titre doit être exactement le même, sinon pas d'image. */
  var VI = {}, VF = [], VN = 0; function plat(t) { return String(t || "").normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/&/g, " et ").replace(/[^a-z0-9]+/g, " ").trim(); }
  function titreP(t) { return String(t || "").replace(/\s*[\(\[].*?[\)\]]/g, "").replace(/\s*[-,:·]?\s*(?:S\d+\s*E\d+|saison\s+\d+.*|[ée]pisode\s+\d+.*)$/i, "").trim(); }
  function visuel(p) {
    if (p.i) return { l: p.i, a: "" }; if (p.att) return null; var t = titreP(p.t), k = plat(t), v = VI[k]; if (v) return v.r || (v.fini ? {} : null); if (k.length < 3 || /\b(journal|meteo|jt|infos?|tele ?achat|telachat|programmes? de la nuit|fin des programmes|a venir)\b/.test(k)) return {};
    v = VI[k] = {}; VF.push(function () { return (tcle() ? tget("/search/multi?language=fr-FR&include_adult=false&query=" + encodeURIComponent(t)).then(function (o) { var x = (o.results || []).filter(function (r) { return (r.media_type === "tv" || r.media_type === "movie") && (r.backdrop_path || r.poster_path) && [r.name, r.title, r.original_name, r.original_title].some(function (n) { return n && plat(n) === k; }); })[0], g = "https://image.tmdb.org/t/p/"; return x ? { l: x.backdrop_path ? g + "w780" + x.backdrop_path : "", a: x.poster_path ? g + "w342" + x.poster_path : "" } : null; }).catch(function () { return null; }) : Promise.resolve(null)).then(function (r) { return r || json("https://api.tvmaze.com/search/shows?q=" + encodeURIComponent(t)).then(function (L) { var z = L.map(function (x) { return x.show; }).filter(function (x) { return x.image && plat(x.name) === k; })[0]; return z ? { l: "", a: String(z.image.original || z.image.medium).replace(/^http:/, "https:") } : null; }); }).then(function (r) { v.r = r; v.fini = 1; }, function () { v.fini = 1; }); }); videV(); return null;
  }
  function videV() { while (VN < 3 && VF.length) { VN++; VF.shift()().then(function () { VN--; videV(); }); } }
  function progP(p, long) { var v = visuel(p), o = { s: p.s, e: p.e, t: p.t }; if (v) { if (v.l) o.l = v.l; if (v.a) o.a = v.a; } else o.w = 1; if (long) { o.d = p.d; o.c = p.c; } return o; }
  /* clés d'API : gardées sur l'Apple TV, jamais renvoyées au téléphone */
  var CK = { tmdb: "", omdb: "" }; function okey() { return String(SP.omdb || "").trim(); }
  function cleMet(k, v) { v = String(v || "").trim(); if (k !== "tmdb" && k !== "omdb") return; if (v && !(k === "tmdb" ? /^[0-9a-f]{32}$/i : /^[0-9a-z]{6,16}$/i).test(v)) { CK[k] = "format"; return; } SP[k] = v; garde("sens", SP, 1); MEM = {}; FM = {}; VI = {}; JB = {}; if (!v) { CK[k] = ""; if (k === "tmdb" && window.onTmdbKey) onTmdbKey(0); return; }
    CK[k] = "essai"; (k === "tmdb" ? tget("/configuration") : json("https://www.omdbapi.com/?i=tt0111161&apikey=" + encodeURIComponent(v)).then(function (o) { if (o.Response !== "True") throw 0; })).then(function () { CK[k] = "ok"; if (k === "tmdb" && window.onTmdbKey) onTmdbKey(1); }, function () { CK[k] = "non"; if (k === "tmdb" && window.onTmdbKey) onTmdbKey(-1); }); }
  function noteImdb(i, t, it, ser) { if (!okey()) return Promise.resolve(null); var b = "https://www.omdbapi.com/?apikey=" + encodeURIComponent(okey()), id = /^tt\d+$/.test(i.imdb_id || i.imdb || "") ? i.imdb_id || i.imdb : ""; return (id ? Promise.resolve(id) : t.id && tcle() ? tget("/" + (ser ? "tv" : "movie") + "/" + t.id + "/external_ids").then(function (o) { return o.imdb_id || ""; }, function () { return ""; }) : Promise.resolve("")).then(function (id) { return json(b + (id ? "&i=" + id : "&t=" + encodeURIComponent(titreP(nm(it))) + (yearOf(it) ? "&y=" + yearOf(it) : "") + "&type=" + (ser ? "series" : "movie"))); }).then(function (o) { return o.Response === "True" && +o.imdbRating ? { n: +o.imdbRating, v: o.imdbVotes || "", id: o.imdbID } : null; }).catch(function () { return null; }); }
  /* tous les réglages de la télé, rubrique par rubrique, pour la recherche */
  var IR = { t: 0, L: [] };
  function reglIndex() { if (IR.L.length && Date.now() - IR.t < 6e4) return IR.L; var s0 = SET.sec, r0 = SET.row, f0 = focused, L = []; SET.row = null; SETS.forEach(function (s) { if (s[0] === "rech") return; L.push({ sec: s[0], i: -1, t: s[2], s: s[3], r: "" }); try { SET.sec = s[0]; renderCatalogs(); [].forEach.call($1("setPane").querySelectorAll(".f"), function (e, i) { var b = e.querySelector("b"), m = e.querySelector("small"), t = (b ? b.textContent : e.placeholder || e.textContent).trim(); if (t && t.length < 90 && !e.closest(".catLine")) L.push({ sec: s[0], i: i, t: t, s: m ? m.textContent.trim().slice(0, 140) : "", r: s[2] }); }); } catch (e) {} }); SET.sec = s0; SET.row = r0; try { renderCatalogs(); if (f0 && document.body.contains(f0)) focused = f0; } catch (e) {} IR = { t: Date.now(), L: L }; return L; }
  function $1(i) { return document.getElementById(i); }
  function reglCherche(q) { var M = plat(q).split(" ").filter(Boolean); if (!M.length) return []; return reglIndex().map(function (x) { var a = plat(x.t), b = plat(x.s + " " + x.r), n = 0; return M.every(function (m) { if (a.indexOf(m) >= 0) { n += a.indexOf(m) ? 2 : 3; return true; } return b.indexOf(m) >= 0 && ++n; }) ? [n + (x.i < 0 ? .5 : 0), x] : null; }).filter(Boolean).sort(function (a, b) { return b[0] - a[0]; }).slice(0, 24).map(function (x) { return x[1]; }); }
  function reglOuvre(sec, i) { go("catalogs"); setOpenSec(sec, true); var e = $1("setPane").querySelectorAll(".f")[i]; if (e) { setFocus(e); try { e.scrollIntoView({ block: "center" }); } catch (x) {} } }
  document.addEventListener("DOMContentLoaded", function () {
    if (typeof SETS === "undefined" || typeof setBuild !== "function") return; SETS.unshift(["rech", "<svg viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\" style=\"width:1.45vw;height:1.45vw;display:block\"><circle cx=\"11\" cy=\"11\" r=\"6.5\"/><path d=\"M16 16l5 5\"/></svg>", "Rechercher", "Trouver un réglage"]); var k = SETS.map(function (s) { return s[0]; }).indexOf("vod"); SETS.splice(k + 1, 0, ["api", "<svg viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"currentColor\" stroke-width=\"1.8\" stroke-linecap=\"round\" stroke-linejoin=\"round\" style=\"width:1.45vw;height:1.45vw;display:block\"><circle cx=\"8\" cy=\"15\" r=\"4.5\"/><path d=\"M11.5 11.5L20 3M16 7l3 3\"/></svg>", "Clés d'API", "TMDB, IMDb : affiches et notes"]); var q = "", sb = setBuild, sa = setAct;
    function lignes() { var L = q ? reglCherche(q) : []; return q ? L.length ? L.map(function (x) { return '<div class="sRow f" data-rg="' + x.sec + "|" + x.i + '"><div class="tx"><b>' + esc(x.t) + "</b><small>" + esc([x.r, x.s].filter(Boolean).join(" · ")) + '</small></div><span class="chev">›</span></div>'; }).join("") : '<div class="snone">Aucun réglage pour « ' + esc(q) + " ».</div>" : '<div class="snone">Appuie sur OK, puis écris ou dicte un mot : texte, aperçu, thème, code parental…</div>'; }
    window.setBuild = function () { sb.apply(this, arguments); var P = $1("setPane"), s = SET.sec; if (!P || SET.row || s !== "rech" && s !== "api" || P.querySelector(".atvC")) return; var n = P.querySelector(".snone"); if (n) n.remove();
      if (s === "rech") { P.insertAdjacentHTML("beforeend", '<div class="fld atvC"><label>Chercher dans les réglages</label><input class="f" id="rgQ" placeholder="Chercher dans les réglages" autocomplete="off"></div><div id="rgL">' + lignes() + "</div>"); var I = $1("rgQ"); I.value = q; I.addEventListener("input", function () { q = I.value.trim(); var L = lignes(); if ($1("rgL")) $1("rgL").innerHTML = L; }); return; }
      var ch = function (c, t, d) { return '<div class="fld atvC"><label>' + t + '</label><input class="f" data-cle="' + c + '" placeholder="' + (SP[c] ? "Clé enregistrée, OK pour la changer" : "OK pour écrire la clé") + '" autocomplete="off"><p class="cleP">' + d + "</p></div>"; };
      P.insertAdjacentHTML("beforeend", ch("tmdb", "Clé TMDB", "Affiches des programmes, casting, résumés. Gratuite sur themoviedb.org, rubrique API.") + ch("omdb", "Clé IMDb (par OMDb)", "Note IMDb sur les fiches. Gratuite sur omdbapi.com, reçue par e-mail.") + '<div class="snone">Plus simple : colle tes clés depuis la télécommande iPhone, onglet Réglages.</div>');
      [].forEach.call(P.querySelectorAll("[data-cle]"), function (I) { I.addEventListener("keydown", function (e) { if (e.key !== "Enter") return; e.preventDefault(); e.stopPropagation(); var c = I.dataset.cle, v = I.value.trim(), n = 0; if (!v) return; cleMet(c, v); I.value = ""; (function f() { var r = CK[c]; if (r === "essai" && n++ < 40) return setTimeout(f, 300); I.placeholder = r === "ok" ? "Clé acceptée" : "OK pour écrire la clé"; toast(r === "ok" ? "Clé acceptée" : r === "format" ? "Cette clé n'a pas le bon format" : "Clé refusée"); })(); }); }); };
    window.setAct = function (el) { var r = el && el.dataset ? el.dataset.rg : ""; if (!r) return sa.apply(this, arguments); r = r.split("|"); reglOuvre(r[0], +r[1]); return true; };
    var st = document.createElement("style"); st.textContent = "#setKeys { display: none !important; } #setSide .sCat { height: 5.7vh !important; min-height: 0 !important; margin-top: 0 !important; margin-bottom: .35vh !important; padding-top: 0 !important; padding-bottom: 0 !important; } .atvC { display: block !important; padding: .6vh 0 1.6vh; } .atvC label { display: block; width: auto; font-size: 1.25vw; font-weight: 600; margin: 0 0 .8vh; } .atvC input { width: 100%; box-sizing: border-box; } .atvC .cleP { font-size: 1.05vw; opacity: .7; margin: .8vh 0 0; }"; document.head.appendChild(st); try { txt296.relis(); } catch (e) {}
  });
  /* films et séries : chaque titre donné au téléphone reçoit un numéro, son adresse ne sort pas d'ici */
  var RG = {}, RU = {}, RN = 0, RS = Math.floor(Math.random() * 1e6).toString(36), MD = { k: "", L: [] }, JB = {}, PERDU = { err: "La liste a changé, reviens en arrière", perdu: 1 };
  function numero(it) { var i = RU[it.u]; if (!i) { i = RU[it.u] = RS + "-" + ++RN; } RG[i] = it; return i; }
  function avance(u) { var k = pf() + u, v = String(RP[k] || "").split(","); return { v: VU[k] ? 1 : 0, p: +v[1] > 0 ? Math.max(1, Math.min(99, Math.round(v[0] * 100 / v[1]))) : 0, s: +v[0] / 1000 || 0, d: +v[1] / 1000 || 0 }; }
  function carte(it, e) { e = e || avance(it.u); var o = { id: numero(it), n: it.sn ? it.sn : nm(it), im: /^https?:/.test(it.logo || "") ? it.logo : "" }; if (it.sn) o.ep = "S" + it.se + " E" + it.ep; var y = it.y || (it.sn ? 0 : yearOf(it)); if (y) o.y = y; if (+it.r) o.r = +it.r; if (e.p) { o.pct = e.p; o.reste = Math.round((e.d - e.s) / 60); } if (e.v) o.vu = 1; return o; }
  function tache(k, f) { var t = JB[k]; if (!t || t.rate && Date.now() - t.t > 8000) { t = JB[k] = { t: Date.now(), r: null }; Promise.resolve().then(f).then(function (r) { t.r = r; t.fini = 1; }, function () { t.fini = 1; t.rate = 1; }); } return t; }
  function xc(it) { var p = String(it.u).split(":"), c = null; cats.forEach(function (x) { if (x.id === (isSerU(it.u) ? p[1] : it.cat || activeId)) c = x; }); return c && c.type !== "m3u" && c.server ? c : null; }
  function infos(it) {
    var ser = isSerU(it.u), c = xc(it), m = /\/movie\/[^\/]+\/[^\/]+\/(\d+)\./.exec(it.u), net1 = function (i) { return ser ? get(xApi(c, "get_series_info", "&series_id=" + it.u.split(":")[2])).then(JSON.parse).then(function (o) { SI[it.u] = o; return o.info || {}; }) : get(xApi(c, "get_vod_info", "&vod_id=" + m[1])).then(JSON.parse).then(function (o) { return o.info || {}; }); };
    var X = c && (ser && it.u.indexOf("mser:") || m) ? net1().catch(function () { return {}; }) : Promise.resolve({}), Q = tcle() ? fiche({ t: nm(it), y: yearOf(it) || "", s: ser }).catch(function () { return {}; }) : Promise.resolve({});
    return Promise.all([X, Q]).then(function (z) { return noteImdb(z[0] || {}, z[1] || {}, it, ser).then(function (n) { z.push(n); return z; }); }).then(function (z) { var i = z[0] || {}, t = z[1] || {}, b = [].concat(i.backdrop_path || [])[0] || "", du = String(i.duration || ""), h = /^(\d+):(\d\d)/.exec(du), g = function (p, w) { return p ? "https://image.tmdb.org/t/p/" + w + p : ""; };
      if (h) du = (+h[1] ? +h[1] + " h " : "") + +h[2] + " min"; else if (/^\d+$/.test(du)) du += " min"; else if (i.episode_run_time > 0) du = i.episode_run_time + " min"; var y = /^[\w-]{11}$/.exec(String(i.youtube_trailer || "").replace(/^.*(?:v=|youtu\.be\/)([\w-]{11}).*$/, "$1"));
      return { imdb: z[2] || null, p: t.ov || i.plot || i.description || "", ge: i.genre || "", du: du === "0 min" ? "" : du, bd: /^https?:/.test(b) ? b : g(t.bd, "w780"), di: t.dir || i.director || "", ca: (t.cast || []).length ? t.cast.slice(0, 12).map(function (x) { return [x.n, x.c || "", g(x.p, "w185")]; }) : String(i.cast || i.actors || "").split(",").map(function (x) { return [x.trim(), "", ""]; }).filter(function (x) { return x[0]; }).slice(0, 12), yt: y ? y[0] : "" }; });
  }
  var SI = {};
  function episodes(it) {
    if (it.u.indexOf("mser:") === 0) return (it.eps || []).slice().sort(function (a, b) { return a.se - b.se || a.ep - b.ep; }).map(function (e) { return ep1(it, e.se, e.ep, e.n, e.u, e.logo, "", ""); });
    var c = xc(it); if (!c) return []; var att = function (n) { return SI[it.u] || n <= 0 ? Promise.resolve(SI[it.u]) : new Promise(function (ok) { setTimeout(ok, 250); }).then(function () { return att(n - 1); }); };
    return att(40).then(function (o) { return o || get(xApi(c, "get_series_info", "&series_id=" + it.u.split(":")[2])).then(JSON.parse); }).then(function (o) { var L = [], b = xBase(c), U1 = encodeURIComponent(c.user), P1 = encodeURIComponent(c.pass), S1 = o.episodes || {}; Object.keys(S1).sort(function (a, b) { return a - b; }).forEach(function (s) { S1[s].forEach(function (e) { var i = e.info || {}, d = /^(\d+):(\d\d):\d\d$/.exec(String(i.duration || "")); L.push(ep1(it, +s, e.episode_num, e.title, b + "/series/" + U1 + "/" + P1 + "/" + e.id + "." + (e.container_extension || "mp4"), i.movie_image, d ? (+d[1] ? +d[1] + " h " : "") + +d[2] + " min" : "", i.plot)); }); }); delete SI[it.u]; return L; });
  }
  function ep1(it, se, ep, t, u, logo, du, p) { t = cleanName(t || "").replace(/^.*?(?:S\d+\s*E\d+|\d+x\d+)\s*[-:·]?\s*/i, ""); if (t.toLowerCase() === nm(it).toLowerCase()) t = ""; return { n: "S" + se + " E" + ep + (t ? " · " + t : ""), t: t, logo: logo || it.logo, g: "Saison " + se, se: se, ep: ep, sr: it.u, sn: nm(it), u: u, du: du, p: p || "" }; }
  function sourcesDe(it) { if (it.src0) return it.src0; var A = [it.u].concat(it.a || []), v = {}, N = {}; try { (sources[it.u] || []).forEach(function (q) { N[q.u] = q.n || ""; }); } catch (e) {} return A.filter(function (u) { return u && !v[u] && (v[u] = 1); }).map(function (u) { return [u, N[u]]; }); }
  var TF = {
    etat: function () { var b = document.querySelector("#topbar .axTab.on"), f = null; try { f = champ(); } catch (e) {} var pr = null, L = J.it && estDirect(J.it) ? progsDe(J.it) : null; if (L && L[0]) pr = progP(L[0]); return { atv: 1260, rep: J.it && J.it.rs ? 1 : 0, prog: pr, aff: J.it && !estDirect(J.it) && /^https?:/.test(J.it.logo || "") ? J.it.logo : "", page: cur === "catalogs" && document.getElementById("rxV") ? "replay" : cur, prof: typeof PROF !== "undefined" && PROF ? PROF.name : "", champ: f ? f.placeholder || "Texte" : "", pin: !!PIN.on, liste: chaines().k, ui: typeof UI_NAME === "undefined" ? "" : UI_NAME, dir: b ? b.textContent.trim() : "" }; },
    page: function (a) { var e = document.querySelector('#topbar [data-axgo="' + String(a.p).replace(/[^a-z]/g, "") + '"]'); if (!e || !e.offsetParent && getComputedStyle(e).display === "none") return { err: "Page indisponible pour ce profil" }; activate(e); return { ok: 1 }; },
    options: function () { var s = __options(); return s ? JSON.parse(s) : { t: "", L: [] }; }, option: function (a) { __option(+a.i); return { ok: 1 }; },
    reglages: function () { go("catalogs"); return { ok: 1 }; }, retour: function () { onTvBack(); return { ok: 1 }; },
    chaines: function () { var c = chaines(); c.L.forEach(function (x, i) { x[4] = nfav(c.O[i].u) ? 1 : 0; }); return { k: c.k, L: c.L }; },
    chaine: function (a) { var c = chaines(), it = c.k === a.k && c.O[+a.i]; if (!it) return { err: "La liste a changé, elle se recharge" }; play(it, zapL(it)); return { ok: 1 }; },
    favori: function (a) { var c = chaines(), it = c.k === a.k && c.O[+a.i]; if (!it) return { err: "La liste a changé, elle se recharge" }; favTel(it); return { ok: 1, on: nfav(it.u) }; },
    epg: function (a) { var c = chaines(), o = {}; if (c.k === a.k) { giVeut((a.L || []).slice(0, 40).map(function (i) { var it = c.O[+i]; if (it) epgDe(it); return it; }).filter(Boolean)); (a.L || []).slice(0, 40).forEach(function (i) { var it = c.O[+i], x = it && progsDe(it); if (x) o[i] = x.slice(0, 2).map(function (p, n) { return n ? { s: p.s, e: p.e, t: p.t } : progP(p); }); }); } return o; },
    prog: function (a) { var c = chaines(), it = a.cur ? J.it : c.k === a.k && c.O[+a.i], L; if (!it) return PERDU; L = progsDe(it); return { n: nm(it), im: /^https?:/.test(it.logo || "") ? it.logo : "", attend: L && !L.some(function (p, i) { return i < 6 && visuel(p) === null; }) ? 0 : 1, L: (L || []).slice(0, 10).map(function (p, i) { return i < 6 ? progP(p, 1) : { s: p.s, e: p.e, t: p.t, d: p.d, c: p.c }; }) }; },
    cles: function (a) { if (a.k) cleMet(a.k, a.v); return { tmdb: { la: tcle() ? 1 : 0, st: CK.tmdb }, omdb: { la: okey() ? 1 : 0, st: CK.omdb } }; },
    mesure: function () { return { vieux: 1 }; }, synchro: function () { return { vieux: 1 }; },
    regl: function (a) { return { L: reglCherche(a.q || "") }; }, reglOuvre: function (a) { reglOuvre(String(a.sec), +a.i); return { ok: 1 }; },
    cherche: function (a) { var R = (window.neutre ? neutre.cherche : gsFind)(String(a.q || "")); TF.R = { vod: (R.vod || []).slice(0, 30), series: (R.series || []).slice(0, 30), live: (R.live || []).slice(0, 20) }; var m = function (it) { return [nm(it), /^https?:/.test(it.logo || "") ? it.logo : ""]; }; return { vod: TF.R.vod.map(m), series: TF.R.series.map(m), live: TF.R.live.map(m), vi: TF.R.vod.map(numero), si: TF.R.series.map(numero) }; },
    ouvre: function (a) { var it = TF.R && TF.R[a.g] && TF.R[a.g][+a.i]; if (!it) return { err: "Refais la recherche" }; if (a.g === "series") openSeries(it); else play(it, [it]); return { ok: 1 }; },
    /* ---- films et séries ---- */
    accueil: function (a) { var ser = a.g === "series", s = NS() || { vod: [], series: [] }, C = [], vu = {}; (nmine("recent", recent) || []).forEach(function (r) { var ep = !!r.sr || /\/series\//.test(r.u || ""); if (C.length > 14 || !r.u || isLive(r) || isSerU(r.u) || r.rs || ep !== ser || r.cat && r.cat !== activeId) return; var k = ep ? r.sr || r.sn || r.u : r.u, e = avance(r.u), x = r; if (vu[k]) return; vu[k] = 1; if (e.v) { if (!ep || !r.nx) return; x = r.nx; e = avance(x.u); if (e.v) return; } else if (!e.p) return; C.push(carte(x, e)); });
      return { suite: C, liste: nmine("myList", myList).filter(function (x) { return !x.cat || x.cat === activeId; }).filter(function (x) { return isSerU(x.u) === ser; }).slice(0, 40).map(function (x) { return carte(fullItem(x)); }), nb: (ser ? s.series : s.vod).length }; },
    medias: function (a) { var ser = a.g === "series", s = NS(); if (!s) return { L: [], G: [], nb: 0 }; var L0 = ser ? s.series : s.vod, k = [activeId, L0.length, a.g, a.c, a.t, a.f, a.q, a.f ? Date.now() / 6e4 | 0 : 0].join("|"), de = +a.de || 0;
      if (MD.k !== k) { var L = a.q ? (window.neutre ? neutre.cherche : gsFind)(String(a.q))[ser ? "series" : "vod"] || [] : L0.slice(); if (a.c) L = L.filter(function (x) { return x.g === a.c; }); if (a.f === "non") L = L.filter(function (x) { return !avance(x.u).v; }); else if (a.f === "4k") L = L.filter(function (x) { return /\b(4K|UHD|2160P?)\b/i.test(x.n + " " + x.g); });
        var T = { note: function (x, y) { return (+y.r || 0) - (+x.r || 0); }, an: function (x, y) { return (yearOf(y) || 0) - (yearOf(x) || 0) || (y.ad || 0) - (x.ad || 0); }, recent: function (x, y) { return (y.ad || 0) - (x.ad || 0); } }[a.t]; if (a.t === "az") L = L.map(function (x) { return [nm(x).toLowerCase(), x]; }).sort(function (x, y) { return x[0] < y[0] ? -1 : x[0] > y[0] ? 1 : 0; }).map(function (x) { return x[1]; }); else if (T && !a.q) L.sort(T); MD = { k: k, L: L }; }
      var o = { nb: MD.L.length, L: MD.L.slice(de, de + 45).map(function (x) { return carte(x); }) }; if (!de) { var g = {}, G = []; L0.forEach(function (x) { if (!g[x.g]) { g[x.g] = 1; G.push([x.g, gnm(x.g) || "Autres"]); } }); o.G = G.slice(0, 300); } return o; },
    fiche: function (a) { var it = RG[a.id]; if (!it) return PERDU; var o = carte(it), t = tache("f|" + it.u, function () { return infos(it); }); o.liste = inList(it.u) ? 1 : 0; o.ser = isSerU(it.u) ? 1 : 0; o.g = gnm(it.g) || ""; if (!t.fini) o.attend = 1; else for (var k in t.r) o[k] = t.r[k];
      if (o.ser) { var s = tache("s|" + it.u, function () { return episodes(it); }); if (!s.fini) o.attend = 1; else { var E = s.r || [], der = -1, enc = -1; o.E = E.map(function (e, i) { var c = carte(e), v = avance(e.u); if (v.v) der = i; else if (v.p) enc = i; return [c.id, e.se, e.ep, e.t, e.du || "", c.pct || 0, c.vu || 0, e.logo && e.logo !== it.logo ? e.logo : "", e.p || ""]; }); o.next = enc >= 0 ? enc : der + 1 < E.length ? der + 1 : 0; o.reste = E.length - o.E.filter(function (e) { return e[6]; }).length; if (!E.length) o.err2 = "Épisodes introuvables chez ton fournisseur"; } } return o; },
    joue: function (a) { var it = RG[a.id], L; if (!it) return PERDU; if (isSerU(it.u)) { openSeries(it); return { ok: 1 }; } if (a.debut) { delete RP[pf() + it.u]; garde("reprise", RP); } L = it.sr && JB["s|" + it.sr]; J.du = ""; play(it, L && L.r && L.r.indexOf(it) >= 0 ? L.r : [it]); return { ok: 1 }; },
    montre: function (a) { var it = RG[a.id]; if (!it) return PERDU; if (isSerU(it.u)) openSeries(it); else openFiche(it, [it]); return { ok: 1 }; },
    vu: function (a) { var it = RG[a.id], k; if (!it) return PERDU; (a.tout && JB["s|" + it.sr] ? JB["s|" + it.sr].r.filter(function (e) { return e.se < it.se || e.se === it.se && e.ep <= it.ep; }) : [it]).forEach(function (e) { k = pf() + e.u; delete RP[k]; if (a.on) VU[k] = Date.now(); else { delete VU[k]; synOte("v", k); } }); garde("vu", VU); garde("reprise", RP); try { loadDone(); loadRes(); } catch (e) {} return { ok: 1 }; },
    liste: function (a) { var it = RG[a.id]; if (!it) return PERDU; listToggle(fullItem(it)); return { ok: 1, on: inList(it.u) ? 1 : 0 }; },
    /* ---- réglages du direct ---- */
    direct: function (a) { var v = a.v, R = function () { try { browse.live.lim = 0; if (cur === "live") showLive(data[activeId].live); } catch (e) {} };
      if (a.k === "av" && /^(0|30|60)$/.test(v)) { Android.uiSetS("liveSec", v); S("liveSec", String(v)); } else if (a.k === "pv") { Android.uiSet("pvAuto", !!v); if (!v) dis("apercu", ""); } else if (a.k === "fr") { Android.setPrefFr(!!v); S("prefFr", !!v); } else if (a.k === "qf" && /^(|hd|fhd|4k)$/.test(v)) { QL.f = v; S("qlFil", v); R(); } else if (a.k === "qb") { QL.best = !!v; S("qlBest", !!v); R(); } else if (a.k === "hl") { HL.on = !!v; S("chHideDead", !!v); R(); }
      var it = J.it, o = { av: String(U.liveSec || 60), pv: U.pvAuto !== false, fr: Android.prefFr(), qf: QL.f || "", qb: !!QL.best, hl: !!HL.on }; if (it && estDirect(it)) { var L = sourcesDe(it); o.src = L.map(function (x, i) { return x[1] || "Source " + (i + 1); }); o.si = L.map(function (x) { return x[0]; }).indexOf(it.u); } return o; },
    source: function (a) { var it = J.it, L, x, n; if (!it || !estDirect(it)) return { err: "Aucun direct en cours" }; L = sourcesDe(it); x = L[a.i == null ? L.map(function (y) { return y[0]; }).indexOf(it.u) : +a.i]; if (!x) return { err: "Source absente" }; n = {}; for (var k in it) n[k] = it[k]; n.u = x[0]; n.a = L.map(function (y) { return y[0]; }).filter(function (u) { return u !== x[0]; }); n.src0 = L; J.n++; va(n, true, guide(it)); return { ok: 1 }; },
    texte: function (a) { var c = null; try { c = champ(); } catch (e) {} if (c) { window.__champ = c; if (a.fin) __texte(String(a.t || "")); else { c.value = String(a.t || ""); c.dispatchEvent(new Event("input", { bubbles: true })); } } else window.onRemoteText && onRemoteText(String(a.t || ""), !!a.fin); return { ok: 1 }; },
    taille: function (a) { if (!window.txt296) return { err: "Interface trop ancienne" }; return a && Object.keys(a).length ? txt296.met(a) : txt296.etat(); }
  };
  window.__tel = function (f, j) { var r; try { r = TF.hasOwnProperty(f) && typeof TF[f] === "function" ? TF[f](j ? JSON.parse(j) : {}) : { err: "Fonction inconnue : mets AND TV à jour" }; } catch (e) { r = { err: String(e && e.message || e) }; } return JSON.stringify(r === undefined ? {} : r); };

  /* ---- 1.7 : la même langue que la télécommande de la Sony (/api/…). Les pages AND TV Mobile pilotent ainsi l'Apple TV sans rien changer.
     L'adresse d'une chaîne ou d'un film ne sort jamais d'ici : le téléphone reçoit un repère, le même d'une fois sur l'autre. ---- */
  var DK = {}, DU = {}, DV = { n: 1, k: "" };
  function repere(it, u) { u = u || it.u; var r = DU[u]; if (!r) { var a = 0x811c9dc5, b = 0x1b873593, i, c; for (i = 0; i < u.length; i++) { c = u.charCodeAt(i); a = Math.imul(a ^ c, 16777619); b = Math.imul(b + c | 0, 0x85ebca6b) ^ (b >>> 13); } r = DU[u] = "atv:" + ((a >>> 0).toString(36) + (b >>> 0).toString(36)); } if (it) DK[r] = it; return r; }
  function http(u) { return /^https?:/.test(u || "") ? u : ""; }
  function limite(p, ms, v) { return Promise.race([p, new Promise(function (ok) { setTimeout(function () { ok(v); }, ms); })]); }
  function epgTout(it) { var g = guide(it), t = Date.now(); return limite(g ? tire("epg", { s: g }).then(JSON.parse).catch(function () { return []; }) : Promise.resolve([]), 15000, []).then(function (L) { L = (Array.isArray(L) ? L : []).filter(function (p) { return p.e > t - 36e5; }); if (L.length) return L.map(function (p) { return { s: p.s, e: p.e, t: p.t, d: String(p.d || "").slice(0, 900), c: p.c || "", i: http(p.i) }; }); giVeut([it]); epgDe(it); return new Promise(function (ok) { var n = 0; (function f() { var L = progsDe(it); if (L || ++n > 24) return ok((L || []).map(function (p) { return { s: p.s, e: p.e, t: p.t, d: p.d, c: p.c, i: p.i }; })); setTimeout(f, 300); })(); }); }); }
  function rpEnCours() { var s = NS(); return s ? s.live.filter(function (x) { return x.ar > 0; }) : []; }
  function rpProgsDe(ch) { var c = null, r = window.giRef && giRef(ch); try { c = catOfItem(ch) || cat(activeId); } catch (e) {} var min = Date.now() - (ch.ar || 1) * 864e5 - 36e5,
    fr = r ? tire("gi", { q: "passe", ids: JSON.stringify([r.id]) }).then(JSON.parse).then(function (o) { return o[r.id] || []; }).catch(function () { return []; }) : Promise.resolve([]),
    fo = c && c.type === "xtream" && ch.sid != null && ch.sid !== "" ? net(xApi(c, "get_simple_data_table", "&stream_id=" + ch.sid)).then(JSON.parse).then(function (z) { return ((z && z.epg_listings) || []).map(function (p) { return { s: (+p.start_timestamp || 0) * 1000, e: (+p.stop_timestamp || 0) * 1000, t: rpDec(p.title) || "Programme", d: rpDec(p.description), ss: p.start, ar: p.has_archive }; }).filter(function (p) { return p.ar == null || +p.ar || p.e > Date.now(); }); }).catch(function () { return []; }) : guide(ch) ? tire("epg", { s: guide(ch) }).then(JSON.parse).catch(function () { return []; }) : Promise.resolve([]);
    return limite(Promise.all([fo, fr]), 20000, [[], []]).then(function (z) { var L = z[0].length ? z[0] : z[1], vu = {}; return L.filter(function (p) { if (!p.s || p.e <= p.s || p.s > Date.now() || p.s < min || vu[p.s]) return false; return vu[p.s] = 1; }).sort(function (a, b) { return a.s - b.s; }).map(function (p) { var q = z[1].filter(function (x) { return Math.min(x.e, p.e) - Math.max(x.s, p.s) > (p.e - p.s) * .5; })[0]; return { s: p.s, e: p.e, t: p.t, d: String(p.d || q && q.d || "").slice(0, 600), ss: p.ss || "", i: http(p.i) || http(q && q.i), c: p.c || q && q.c || "" }; }); }); }
  function episode(e) { return { n: e.n, u: repere(e), logo: http(e.logo), p: e.p || "", du: e.du || "" }; }
  var PROPRE = { err: "Réglage propre à la télé Sony", plate: "atv" };
  var DS = {
    status: function () { var s = NS(), k = s ? activeId + "|" + s.live.length + "|" + s.vod.length + "|" + s.series.length : ""; if (k !== DV.k) { DV.k = k; DV.n++; } return { ok: true, plate: "atv", ver: "31.5", adb: "ok", catVer: DV.n + (DV.b = DV.b || Date.now() % 1e6 * 1000), hasCat: !!s }; },
    live: function () { var c = chaines(), G = [], v = {}; c.L.forEach(function (x) { if (x[1] && !v[x[1]]) { v[x[1]] = 1; G.push(x[1]); } }); return { ch: c.L.map(function (x, i) { return [x[2], x[0], x[1], x[3], repere(c.O[i])]; }), groups: G }; },
    epg: function (q) { var it = chaines().O[+q.i]; return it ? epgTout(it) : []; },
    cat: function () { var s = NS(); if (!s) return { empty: true }; var F = {}; nmine("favs", favs).forEach(function (f) { F[f.u] = 1; }); var P = function (L, ser) { var G = {}, o = [], R = L.map(function (it) { var g = gnm(it.g) || ""; if (g && !G[g]) { G[g] = 1; o.push(g); } return [typeof nmC === "function" ? nmC(it) : nm(it), repere(it), g, http(it.logo), it.r || 0, yearOf(it) || 0, it.ad || 0, F[it.u] ? 1 : 0]; }); return { rows: R, groups: o }; }; var c = cat(activeId) || {}; return { v: 1, at: Date.now(), name: c.name || "", type: "atv", vod: P(s.vod), series: P(s.series) }; },
    info: function (q) { var it = DK[q.u]; if (!it) return { err: "Titre introuvable : la liste a changé" }; var ser = isSerU(it.u); return limite(infos(it), 25000, {}).then(function (i) { var o = { p: i.p || "", ge: i.ge || "", du: i.du || "", di: i.di || "", ca: (i.ca || []).map(function (x) { return x[0]; }).join(", "), bd: i.bd || "", y: String(yearOf(it) || ""), r: i.imdb ? String(i.imdb.n) : it.r ? String(it.r) : "" }; if (!ser) return o; return limite(Promise.resolve(episodes(it)).catch(function () { return []; }), 25000, []).then(function (E) { var S = [], M = {}; JB["s|" + it.u] = { t: Date.now(), fini: 1, r: E }; E.forEach(function (e) { if (!M[e.se]) { M[e.se] = { s: e.se, eps: [] }; S.push(M[e.se]); } M[e.se].eps.push(episode(e)); }); o.seasons = S; return o; }); }); },
    replay: function (q) { var L = rpEnCours(); if (q.c != null) return L[+q.c] ? rpProgsDe(L[+q.c]) : []; return { name: (cat(activeId) || {}).name || "", app: true, ch: L.map(function (x, i) { return { i: i, n: nm(x), no: numOf(x) || 0, logo: http(x.logo), ar: x.ar, u: repere(x), gi: (window.giRef && giRef(x) || {}).id || "" }; }) }; },
    replayplay: function (q, o) { var ch = rpEnCours()[+o.c]; if (!ch || !(+o.s > 0)) return { ok: false }; rpPlay(ch, +o.s, Math.max(1, +o.d || 60), String(o.t || "Replay"), String(o.ss || "")); return { ok: true }; },
    play: function (q, o) { var c, it, L; if (o.type === "live") { it = chaines().O[+o.i]; if (!it) return { ok: false }; play(it, zapL(it)); return { ok: true }; } L = (o.list || []).map(function (x) { return DK[x.u]; }).filter(Boolean); it = DK[((o.list || [])[+o.index || 0] || {}).u]; if (!it) return { ok: false, err: "Titre introuvable : recharge la liste" }; if (isSerU(it.u)) openSeries(it); else { J.du = ""; play(it, L.length ? L : [it]); } return { ok: true }; },
    fav: function (q, o) { if (o.a === "toggle" && DK[o.u]) favTel(DK[o.u]); return { ok: true, on: !!(DK[o.u] && nfav(DK[o.u].u)), favs: nmine("favs", favs).map(function (f) { var r = f; try { r = resolve(f); } catch (e) {} return { u: repere(r.u === f.u ? r : f), n: nm(r) || f.n, logo: http(r.logo || f.logo), kind: f.kind || "vod" }; }) }; },
    gi: function (q) { var m = q.m; return limite(tire("gi", m === "ch" ? { q: "ch" } : { q: String(q.ids).indexOf("#sport") >= 0 ? "sport" : m === "past" ? "passe" : "prog", ids: q.ids || "[]" }).then(JSON.parse), 25000, m === "ch" ? [] : {}).catch(function () { return m === "ch" ? [] : {}; }); },
    vpn: function (q, o) { return o && "ici" in o ? limite(net("https://www.cloudflare.com/cdn-cgi/trace").then(function (t) { return { ok: true, ici: { ip: (/^ip=(.+)$/m.exec(t) || [])[1] || "", pays: (/^loc=(.+)$/m.exec(t) || [])[1] || "" } }; }), 9000, { ok: false }).catch(function () { return { ok: false }; }) : PROPRE; },
    text: function (q, o, b) { var f = null; try { f = champ(); } catch (e) {} if (f) { window.__champ = f; if (q.enter === "1") __texte(b); else { f.value = b; f.dispatchEvent(new Event("input", { bubbles: true })); } } else if (window.onRemoteText) onRemoteText(b, q.enter === "1"); return { ok: true, via: "atv" }; },
    cats: function (q, o) { var r = {}; try { r = JSON.parse(remoteCats(JSON.stringify({ text: o.text, apply: o.apply, name: o.name, use: o.use, del: o.del, test: o.test }))); } catch (e) {} var z = function (c) { return { id: c.id, name: c.name, type: c.type, server: "", user: "", pass: "", fmt: "", url: "", epg: "", src: c.src, exists: c.exists, fav: c.fav, active: c.active, n: c.n, test: c.test }; }; r.cats = (r.cats || []).map(z); if (r.found) r.found = r.found.map(z); r.plate = "atv"; return r; },
    ici: function () { var it = J.it, c = chaines(), i = it ? c.O.map(function (x) { return x.u; }).indexOf(it.u) : -1; return { u: it ? repere(trouve(it.u) || it) : "", ix: i < 0 ? null : i, no: i < 0 ? 0 : c.L[i][2], count: J.L.length, idx: J.i, sr: it && it.sr ? repere({ u: it.sr, n: it.sn || "" }, it.sr) : "", g: it && it.g || "", rep: !!(it && it.rs) }; },
    touche: function (q) { var k = q.k; if (k === "Home") { var e = document.querySelector("#topbar [data-axgo=home]"); if (e) activate(e); } else if (/^(Red|Green|Yellow|Blue)$/.test(k)) onTvAction({ Red: "info", Green: "guide", Yellow: "chlist", Blue: "nav" }[k]); else if (k === "GGuide") onTvAction("guide"); else if (k === "Display") onTvAction("info"); else if (/^Num\d$/.test(k)) { clearTimeout(DS.nt); DS.nu = (DS.nu || "") + k.slice(3); dis("avis", "Chaîne " + DS.nu); DS.nt = setTimeout(function () { var n = +DS.nu; DS.nu = ""; playNumber(n); }, 1400); } return { ok: 1 }; }
  };
  /* le catalogue n'est lu que quand une page de la télé en a besoin : le téléphone peut le demander avant */
  ["live", "cat", "replay", "epg", "info", "play", "replayplay"].forEach(function (k) { var f = DS[k]; DS[k] = function (q, o, b) { if (gsSrc() || typeof ensure !== "function" || !activeId) return f(q, o, b); return limite(Promise.resolve(ensure(activeId)).catch(function () {}), 40000).then(function () { return f(q, o, b); }); }; });
  window.__sony = function (id, u, b) { var i = u.indexOf("?"), p = (i < 0 ? u : u.slice(0, i)).replace(/^\/api\//, ""), q = {}, o = {}, r; if (i >= 0) u.slice(i + 1).split("&").forEach(function (x) { var k = x.split("="); try { q[decodeURIComponent(k[0])] = decodeURIComponent((k[1] || "").replace(/\+/g, " ")); } catch (e) {} }); try { o = JSON.parse(b || "{}") || {}; } catch (e) {}
    try { r = DS.hasOwnProperty(p) && typeof DS[p] === "function" ? DS[p](q, o, b || "") : PROPRE; } catch (e) { r = { err: String(e && e.message || e) }; }
    Promise.resolve(r).catch(function (e) { return { err: String(e && e.message || e) }; }).then(function (x) { dis("rend", id, JSON.stringify(x === undefined ? {} : x)); }); };

  /* réglages propres à l'Apple TV : protégés par le code des parents s'il existe */
  window.__reglages = function () { pinAsk("Réglages Apple TV", function (ok) { if (ok) dis("reglages", !!SP.pinH, !!tcle()); }); };

  /* ---- 1.4 : même historique que sur la télé Sony ---- */
  var TB = {}; try { TB = JSON.parse(localStorage.getItem("onda_synT") || "{}"); } catch (e) {}
  function synOte(n, k) { TB[n + "|" + k] = Date.now(); taille(TB, 400); try { localStorage.setItem("onda_synT", JSON.stringify(TB)); } catch (e) {} }
  function synCle(id, k) { var p = id ? "P:" + id + "|" : ""; return p ? k.indexOf(p) === 0 ? k.slice(p.length) : null : k.indexOf("P:") === 0 ? null : k; }
  /* reprises et « déjà vu » : [heure, valeur], ou [-heure] pour ce qui a été retiré */
  function synLecteur(id, n) { var o = {}, k, u, v; for (k in (n === "p" ? RP : VU)) { u = synCle(id, k); if (u == null) continue; if (n === "v") o[u] = [Math.max(1, +VU[k] || 1), 1]; else { v = RP[k].split(","); o[u] = [Math.max(1, +v[2] || 1), v[0] + "," + v[1]]; } } for (k in TB) if (k.charAt(0) === n) { u = synCle(id, k.slice(2)); if (u != null && !o[u]) o[u] = [-TB[k]]; } return o; }
  function synchro(main) { if (!window.__syn || !T.syn && !main) return; try { var D = __syn.releve(); for (var q in D.P) { D.P[q].p = synLecteur(D.ids[q], "p"); D.P[q].v = synLecteur(D.ids[q], "v"); } dis("synchro", JSON.stringify({ v: 1, P: D.P }), main ? 1 : 0); } catch (e) { dis("erreur", "synchro : " + e.message); } }
  window.__synchro = synchro; window.__synOn = function (b) { T.syn = !!b; };
  window.__synRetour = function (R, main) { try {
    var nb = 0, com = 0, D = __syn.releve(), H = Date.now() + 864e5; for (var q in R.P) { if (!(q in D.ids)) continue; com++; ["v", "p"].forEach(function (n) { var X = R.P[q][n] || {}, L = synLecteur(D.ids[q], n), px = D.ids[q] ? "P:" + D.ids[q] + "|" : "", M = n === "p" ? RP : VU; for (var u in X) { var t = X[u][0], k = px + u; if (!t || Math.abs(t) > H || L[u] && Math.abs(L[u][0]) >= Math.abs(t)) continue; if (t > 0) { if (n === "p" && !/^\d{1,12},\d{1,12}$/.test(X[u][1])) continue; delete M[k]; M[k] = n === "p" ? X[u][1] + "," + t : t; delete TB[n + "|" + k]; nb++; } else { if (k in M) { delete M[k]; nb++; } TB[n + "|" + k] = -t; } } }); }
    for (var k in VU) if (RP[k] && +(RP[k].split(",")[2] || 1) < VU[k]) delete RP[k]; taille(RP, 400); taille(VU, 1500); taille(TB, 400); garde("reprise", RP); garde("vu", VU); try { localStorage.setItem("onda_synT", JSON.stringify(TB)); } catch (e) {}
    nb += __syn.applique(R); if (nb) __syn.montre(); var tot = nb + (R.nb || 0); if (main) dis("avis", !com ? "Sony trouvée, mais aucun profil commun : donne le même nom et le même type aux profils des deux télés" : tot ? "Historique synchronisé : " + tot + " changement" + (tot > 1 ? "s" : "") : "Les deux télés ont déjà le même historique"); return nb;
  } catch (e) { dis("erreur", "synchro : " + e.message); } };
  window.__synChange = function () { synchro(); }; setTimeout(synchro, 9000); setInterval(synchro, 90000);

  /* ---- import depuis la télé Sony : son catalogue et les listes du profil, sur le réseau de la maison ---- */
  window.__importe = function (cat, vu) {
    try {
      var c = JSON.parse(cat), o = vu ? JSON.parse(vu).apercu || {} : {}, n = 0;
      if (c.type === "xtream" && c.xb && c.xu) { importCats(JSON.stringify([{ type: "xtream", name: c.name || "Ma Sony", server: c.xb, user: c.xu, pass: c.xp, fav: true }])); n = 1; }
      var k = function (x) { return typeof profKey === "function" ? profKey(x) : x; };
      var ici = cats.length ? cats[cats.length - 1].id : activeId, mets = function (L) { return L.map(function (x) { if (x && x.cat) x.cat = ici; return x; }); };
      if (n) cats.forEach(function (x) { if (x.server === c.xb && x.user === c.xu) ici = x.id; });
      [["favs", "favs"], ["recent", "recent"], ["myList", "myList"]].forEach(function (x) { if (Array.isArray(o[x[0]]) && o[x[0]].length) S(x[0] === "favs" ? pk("favs") : k(x[1]), mets(o[x[0]])); });
      return n ? "1" : "Le catalogue actif de la Sony n'est pas de type Xtream : ajoute-le à la main dans Réglages, Mes catalogues";
    } catch (e) { return "Réponse de la Sony illisible"; }
  };
  /* ---- 1.7.3 : l'écran des mises à jour montre les vraies versions, celles de cette Apple TV et celles de GitHub ---- */
  var MJ = { t: 0, ui: null, atv: null, err: "", lance: 0 }, GH = "https://aliand0810.github.io/Telecommande/andtv/";
  function mjLa() { return document.querySelector("#catalogs [data-mja]"); }
  function mjLit() { MJ.t = Date.now(); MJ.err = ""; Promise.all(["ui.json", "atv.json"].map(function (f) { return net(GH + f + "?t=" + MJ.t).then(JSON.parse); })).then(function (R) { MJ.ui = R[0]; MJ.atv = R[1]; }).catch(function (e) { MJ.err = "GitHub ne répond pas (" + (e && e.message || "pas de réseau") + ")"; }).then(function () { if (mjLa()) showMaj(); }); }
  function mjEcran() {
    if (Date.now() - MJ.t > 60000) mjLit();
    var neuve = MJ.ui && MJ.ui.n > UI_N, app = MJ.atv && (T.bt ? +MJ.atv.appB > +T.bt : parseFloat(MJ.atv.app) > parseFloat(T.version || 0)), dl = MJ.lance && Date.now() - MJ.lance, bloc = function (n, v, t, c) { return '<div style="flex:1"><div>' + n + '</div><div class="majBig">' + esc(v) + '</div><div style="margin-top:1vh"' + (c ? ' class="majNew"' : "") + ">" + t + "</div></div>"; };
    var att = MJ.err ? "Vérification impossible" : "Vérification…", h = '<div class="rowT">Mises à jour d\'AND TV</div><div class="majBox" data-mja="1"><div style="display:flex;gap:3vw">' +
      bloc("Interface (menus, films, sport)", UI_NAME, !MJ.ui ? att : neuve ? esc(MJ.ui.name) + " est disponible" : "À jour", neuve) + bloc("Application (lecteur, télécommande)", T.version || "?", !MJ.atv ? att : app ? esc(MJ.atv.app) + " est disponible" : "À jour", app) + "</div>" +
      (MJ.err ? '<div style="margin-top:1.6vh">' + esc(MJ.err) + ". Vérifie le Wi-Fi puis réessaie.</div>" : "") +
      (neuve && dl ? '<div style="margin-top:1.6vh">' + (dl < 45000 ? "Téléchargement en cours. AND TV se rechargera toute seule." : "L'installation n'a pas abouti. Ferme complètement AND TV, rouvre-la et réessaie ici.") + "</div>" : neuve && MJ.ui.notes ? '<div style="margin-top:1.6vh;opacity:.85">' + esc(MJ.ui.notes) + "</div>" : "") + "</div>" +
      '<div class="fld"><div class="btn prim f" data-act="majchk">' + (neuve ? "Installer l'interface " + esc(MJ.ui.name) : "Rechercher une mise à jour") + '</div><div class="btn f" data-act="back" style="margin-left:1vw">Retour</div></div>' +
      '<div class="phSteps" style="margin-top:1.4vh;max-width:60vw;opacity:.9">' + (app ? "L'application " + esc(MJ.atv.app) + " s'installe avec atvloadly : Apple interdit à une application de se remplacer elle-même." : "L'interface se met à jour ici, ou toute seule à l'ouverture. L'application s'installe avec atvloadly, car Apple interdit à une application de se remplacer elle-même.") + "</div>" + (typeof repHtml === "function" ? repHtml() : "");
    var av = typeof focused !== "undefined" && focused && focused.dataset && focused.dataset.act; $("catalogs").innerHTML = h; setFocus(document.querySelector('#catalogs [data-act="' + (av || "majchk") + '"]') || document.querySelector('#catalogs [data-act="majchk"]'));
  }
  document.addEventListener("DOMContentLoaded", function () { if (typeof showMaj === "function") window.showMaj = mjEcran; if (typeof showPhone === "function") window.showPhone = function () { try { SET.row = null; } catch (e) {} dis("telephone"); }; });
  window.addEventListener("error", function (e) { dis("erreur", String(e.message) + " @" + e.lineno + ":" + e.colno); });
})();
