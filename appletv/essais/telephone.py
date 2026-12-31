"""Vérifie la télécommande servie par l'application dans le simulateur : page, refus sans clé, état, touche, options."""
import json, subprocess, sys, time, urllib.request as u, urllib.error
ID = sys.argv[1]; K = I = ""; B = "http://127.0.0.1:8899"; o = u.build_opener(u.ProxyHandler({}))
def post(c, f, a=None):
    try: return json.load(o.open(u.Request(B + "/api", json.dumps({"f": f, "a": a or {}}).encode(), {"X-Cle": c}), timeout=20))
    except urllib.error.HTTPError as e: return "HTTP %d" % e.code
try:
    print("tel page", len(o.open(B + "/", timeout=10).read())); print("tel sans clé", post("x", "etat"))
    c = "0123456789abcdef" * 2; subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", ID, "fr.aliandpro.andtv", "-telCle", c]); time.sleep(16)
    for f, a in [("etat", 0), ("touche", {"k": "B"}), ("etat", 0), ("page", {"p": "live"}), ("options", 0), ("etat", 0), ("options", 0), ("chaines", 0), ("cherche", {"q": "film"}), ("page", {"p": "vod"}), ("mesure", 0), ("chaine", "C"), ("etat", 0), ("mesure", {"ecran": True}), ("mesure", 0), ("mesure", {"ecran": False}), ("options", 0), ("etat", 0), ("maj", 0), ("taille", 0), ("cles", 0), ("cles", {"k": "tmdb", "v": "xx"}), ("regl", {"q": "apercu"}), ("reglOuvre", {"sec": "api", "i": 0}), ("chaines", 0), ("epg", "E"), ("prog", "E"), ("prog", {"cur": 1}), ("direct", 0), ("direct", {"k": "av", "v": "30"}), ("source", 0), ("etat", 0), ("video", {"op": "ferme"}), ("accueil", {"g": "vod"}), ("medias", {"g": "vod", "t": "az"}), ("fiche", "F"), ("fiche", "F"), ("joue", "F"), ("etat", 0), ("etat", 0)]:
        a = {"k": K, "i": 2} if a == "C" else {"k": K, "i": 1, "L": [0, 1, 2]} if a == "E" else {"id": I} if a == "F" else a; t = time.time(); r = post(c, f, a); K = r.get("k", K) if isinstance(r, dict) else K; I = r["L"][0]["id"] if f == "medias" and isinstance(r, dict) and r.get("L") else I; print("tel", f, "%.2f s" % (time.time() - t), json.dumps(r, ensure_ascii=False)[:260]); time.sleep(14 if f in ("chaine", "joue", "source") else 1.5)
except Exception as e: print("tel échec", repr(e))

try:
    subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", ID, "fr.aliandpro.andtv", "-telCle", c, "-suite", open("essais/chrono/suite.txt").read()]); time.sleep(36)
    for i in range(6):
        try: o.open(B + "/", timeout=5).read(); break
        except Exception as e: print("tel porte fermée", i, repr(e)); time.sleep(3)
    for op, x in [("", 0), ("texte", 1), ("texte", 2), ("resultat", 0), ("resultat", 0), ("texte", 0), ("decale", 1), ("decale", -30), ("periode", 1), ("periode", -1), ("chrono", 0)]:
        if op: post(c, "video", {"op": op, "s": x}); time.sleep(1.5)
        v = post(c, "etat").get("video", {}); print("tel match", op, v.get("match"), json.dumps(v.get("film"), ensure_ascii=False), v.get("pos"), v.get("chrono"), v.get("lu"), v.get("cale"))
        if op == "texte": print("tel texte", v.get("texte")); subprocess.run(["xcrun", "simctl", "io", ID, "screenshot", "../sortie/ecran-texte%d.png" % x])
        if op == "resultat" and v.get("film", {}).get("tout"): subprocess.run(["xcrun", "simctl", "io", ID, "screenshot", "../sortie/ecran-chronoresultat.png"])
except Exception as e: print("tel échec match", repr(e))

try:
    subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", ID, "fr.aliandpro.andtv", "-telCle", c, "-syn", "YES", "-synIp", "127.0.0.1:8991"]); time.sleep(26); print("tel synchro", post(c, "synchro"))
    r = post(c, "synchro", {"op": "lance"}); print("tel synchro lance", r); subprocess.run(["xcrun", "simctl", "io", ID, "screenshot", "../sortie/ecran-synchro.png"]); print("tel synchro stop", post(c, "synchro", {"op": "stop"}))
except Exception as e: print("tel échec synchro", repr(e))

try:
    subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", ID, "fr.aliandpro.andtv", "-telCle", c, "-suite", open("essais/chrono/fiche.txt").read()]); time.sleep(50)
    def vue(n): subprocess.run(["xcrun", "simctl", "io", ID, "screenshot", "../sortie/ecran-fiche%s.png" % n]); v = post(c, "etat").get("video", {}); print("tel fiche", n, v.get("match"), json.dumps(v.get("film"), ensure_ascii=False), v.get("pos"), flush=True)
    def k(x, n=1):
        for _ in range(n): post(c, "touche", {"k": x}); time.sleep(.4)
    vue(0); post(c, "action", {"n": "info"}); time.sleep(7); vue(1); k("O"); time.sleep(4); vue(2); k("H", 6); k("O"); time.sleep(1); vue(3); k("O"); k("B"); k("O"); time.sleep(1.5); vue(4); k("O"); time.sleep(1); vue(5)
    k("R"); time.sleep(1); F = post(c, "film").get("film", {}); print("tel film", {q: (len(F[q]) if isinstance(F[q], list) else F[q]) for q in F}, flush=True); v = post(c, "etat")["video"]; print("tel avant", v.get("x"), v.get("fv"), v.get("pos")); t = [q[0] for q in F["K"] if q[1] == "but"][0]; post(c, "video", {"op": "moment", "s": (t - 15000) / 1000}); time.sleep(4); v = post(c, "etat")["video"]; print("tel apres", t, v.get("x"), v.get("pos"), v["film"]["s"], flush=True)
except Exception as e: print("tel échec fiche", repr(e))

try:
    subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", ID, "fr.aliandpro.andtv", "-telCle", c]); time.sleep(20); r = post(c, "partout", {"op": "ouvre"}); print("tel partout code", len(r.get("code", ""))); 
    for i in range(6): time.sleep(4); r = post(c, "partout"); print("tel vrais relais", r.get("relie"), flush=True)
    d = r["code"]; post(c, "partout", {"op": "nouveau"}); print("tel nouveau", post(c, "partout")["code"] != d); post(c, "partout", {"op": "coupe"}); time.sleep(1); print("tel coupe", post(c, "partout"))
except Exception as e: print("tel échec partout", repr(e))
