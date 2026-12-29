"""Vérifie la télécommande servie par l'application dans le simulateur : page, refus sans clé, état, touche, options."""
import json, subprocess, sys, time, urllib.request as u, urllib.error
ID = sys.argv[1]; B = "http://127.0.0.1:8899"; o = u.build_opener(u.ProxyHandler({}))
def post(c, f, a=None):
    try: return json.load(o.open(u.Request(B + "/api", json.dumps({"f": f, "a": a or {}}).encode(), {"X-Cle": c}), timeout=20))
    except urllib.error.HTTPError as e: return "HTTP %d" % e.code
try:
    print("tel page", len(o.open(B + "/", timeout=10).read())); print("tel sans clé", post("x", "etat"))
    subprocess.run(["xcrun", "simctl", "launch", ID, "fr.aliandpro.andtv"]) ; time.sleep(1)
    c = subprocess.run(["xcrun", "simctl", "spawn", ID, "defaults", "read", "fr.aliandpro.andtv", "telCle"], capture_output=True, text=True).stdout.strip(); print("tel clé", len(c))
    for f, a in [("etat", 0), ("touche", {"k": "B"}), ("etat", 0), ("page", {"p": "live"}), ("options", 0), ("etat", 0), ("options", 0), ("chaines", 0), ("cherche", {"q": "film"}), ("maj", 0), ("taille", 0)]:
        t = time.time(); r = post(c, f, a); print("tel", f, "%.2f s" % (time.time() - t), json.dumps(r, ensure_ascii=False)[:260]); time.sleep(1.5)
except Exception as e: print("tel échec", repr(e))
