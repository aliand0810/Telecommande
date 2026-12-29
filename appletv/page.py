"""Prépare le dossier Page : la même interface que la télé Sony, avec ses images."""
import json, os, shutil
R = os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."); P = os.path.join(R, "appletv", "Page")
shutil.rmtree(P, ignore_errors=True); os.makedirs(P)
u = json.load(open(R + "/andtv/ui.json", encoding="utf-8")); o = json.load(open(R + "/andtv/" + u["file"], encoding="utf-8"))
open(P + "/index.html", "w", encoding="utf-8").write(o["h"].replace('content="width=device-width, initial-scale=1"', 'content="width=1280"', 1))
W = R + "/appletv/Web/"; shutil.copy(W + "tel.html", P + "/tel.html"); shutil.copy(W + "atv.txt", P + "/atv.txt"); shutil.copy(R + "/icone-mobile-180.png", P + "/tel-icone.png")
open(P + "/version.txt", "w").write(str(u["n"]))
for n in sorted(os.listdir(R + "/essai")):
    s = R + "/essai/" + n
    if n in ("index.html", "propo.html", "intro.mp4", "sw.js", "web.js", "demo.js", "demo-player.js", "manifest.webmanifest"): continue
    (shutil.copytree if os.path.isdir(s) else shutil.copy)(s, P + "/" + n)
print("page", u["name"], sum(len(f) for _, _, f in os.walk(P)), "fichiers")
