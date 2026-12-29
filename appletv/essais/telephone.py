"""Vérifie la télécommande servie par l'application dans le simulateur : page, refus sans clé, état, touche, options."""
import json, subprocess, sys, time, urllib.request as u, urllib.error
ID = sys.argv[1]; K = I = ""; B = "http://127.0.0.1:8899"; o = u.build_opener(u.ProxyHandler({}))
def post(c, f, a=None):
    try: return json.load(o.open(u.Request(B + "/api", json.dumps({"f": f, "a": a or {}}).encode(), {"X-Cle": c}), timeout=20))
    except urllib.error.HTTPError as e: return "HTTP %d" % e.code
try:
    print("tel page", len(o.open(B + "/", timeout=10).read())); print("tel sans clé", post("x", "etat"))
    c = "0123456789abcdef" * 2; subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", ID, "fr.aliandpro.andtv", "-telCle", c]); time.sleep(16)
    for f, a in [("direct", 0), ("maj", {"op": "cherche"}), ("maj", 0)]: print("tel avant", f, json.dumps(post(c, f, a), ensure_ascii=False)[:200])
    time.sleep(14)
    for f, a in [("etat", 0), ("direct", 0), ("accueil", {"g": "vod"}), ("medias", {"g": "vod"})]: print("tel apres", f, json.dumps(post(c, f, a), ensure_ascii=False)[:200])
    print("tel page", len(o.open(B + "/", timeout=10).read())); subprocess.run(["xcrun", "simctl", "launch", "--terminate-running-process", ID, "fr.aliandpro.andtv", "-telCle", c]); time.sleep(16)
    print("tel redemarre", json.dumps(post(c, "direct"), ensure_ascii=False)[:160], json.dumps(post(c, "maj"))[:120])
except Exception as e: print("tel échec", repr(e))
