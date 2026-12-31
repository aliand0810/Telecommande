"""Faux fournisseur pour les essais dans le simulateur : catalogue, guide et vidéo de mire."""
import http.server, os, time, re
D = os.path.dirname(os.path.abspath(__file__)); HLS = "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8"
G = [("FR| TNT", "Horizon HD"), ("FR| TNT", "Canal Lagon HD"), ("FR| SPORT", "Arena 1"), ("FR| SPORT", "Arena 2"), ("FR| INFO", "Info Direct"), ("FR| ENFANTS", "Dessins")]
B = "http://127.0.0.1:8991"
M = '#EXTM3U url-tvg="%s/guide.xml"\n' % B + "".join('#EXTINF:-1 tvg-id="C%d.fr" group-title="%s",%s\n%s/live/a/b/%d.m3u8\n' % (i, g, n, B, i) for i, (g, n) in enumerate(G)) + '#EXTINF:-1 group-title="FILMS",Les Lumières du port (2021)\n%s/movie/a/b/77.mkv\n#EXTINF:-1 group-title="FILMS",Documentaire (2020)\n%s/movie/a/b/78.mkv\n' % (B, B)
def xml():
    t = time.time() - 5400; f = lambda x: time.strftime("%Y%m%d%H%M%S +0000", time.gmtime(x)); o = '<?xml version="1.0"?><tv>'
    for i in range(6): o += '<channel id="C%d.fr"><display-name>C%d</display-name></channel>' % (i, i)
    for i in range(6):
        for k in range(8): o += '<programme start="%s" stop="%s" channel="C%d.fr"><title>%s</title><desc>Au large d’un archipel, une équipe de plongeurs suit la vie du récif pendant une année entière, des courants d’hiver aux grandes pontes de l’été.</desc><category>Magazine</category></programme>' % (f(t + k * 3600), f(t + k * 3600 + 3600), i, ['Les Gardiens du lagon', 'Archipels, une année sous la mer', 'Le Journal du soir', 'Terres du Nord'][(k + i) % 4])
    return o + "</tv>"
T0 = time.time(); N = {}; TS = open(D + "/direct.ts", "rb").read(); DEBIT = len(TS) / 120
CLES = [o for o in range(0, len(TS), 188) if TS[o + 1] & 0x5F == 0x41 and TS[o + 2] == 0 and TS[o + 3] & 0x20 and TS[o + 4] and TS[o + 5] & 0x40] + [len(TS)]
def seg(i): return TS[:564] + TS[CLES[i * 2]:CLES[i * 2 + 2]]
DB = {}
def s_debut(p): return DB.setdefault(p, time.time())
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(s, *a): print(s.path, s.headers.get("Range"), flush=True)
    def do_POST(s):   # une fausse Sony : garde la moitié d'un film de plus
        import json; n = int(s.headers.get("Content-Length") or 0); o = json.loads(s.rfile.read(n)); P = o["P"]; print("synchro", s.path, n, list(P), {k: [len(v[x]) for x in "rlfpv"] for k, v in P.items()}, flush=True)
        for k in P: P[k]["p"]["http://127.0.0.1:8991/movie/a/b/77.mkv"] = [int(time.time() * 1000), "600000,6000000"]
        b = json.dumps({"ok": 1, "P": P, "nb": 0}).encode(); s.send_response(200); s.send_header("Content-Length", str(len(b))); s.end_headers(); s.wfile.write(b)
    def do_GET(s):
        p = s.path.split("?")[0]
        t = (time.time() - T0) % 90; N[p] = N.get(p, 0) + 1
        if p == "/live/a/b/2.ts":   # direct continu, coupé toutes les 9 s, une reconnexion sur trois refusée
            if N[p] % 3 == 2: s.send_response(502); s.send_header("Content-Length", "0"); s.end_headers(); return
            s.send_response(200); s.send_header("Content-Type", "video/mp2t"); s.send_header("Connection", "close"); s.end_headers(); s.close_connection = True; o = int(t * DEBIT) // 188 * 188; f = time.time(); t0 = time.time()
            try:
                while time.time() - f < 9: z = int((t + 6 + time.time() - t0) * DEBIT); s.wfile.write(TS[o:z]); o = z; time.sleep(.1)
            except Exception: pass
            return
        if p == "/live/a/b/2.m3u8": s.send_response(404); s.send_header("Content-Length", "0"); s.end_headers(); return
        if p in ("/live/a/b/7.m3u8", "/live/a/b/8.m3u8"): s.send_response(404); s.send_header("Content-Length", "0"); s.end_headers(); return
        if p in ("/live/a/b/7.ts", "/live/a/b/8.ts"):   # 7 se tait au bout de 14 s, 8 marche toujours
            s.send_response(200); s.send_header("Content-Type", "video/mp2t"); s.send_header("Connection", "close"); s.end_headers(); s.close_connection = True; d0 = s_debut("7"); o = int((time.time() - d0) % 60 * DEBIT) // 188 * 188; t = o / DEBIT; t0 = time.time()
            try:
                while time.time() - t0 < 45:
                    if p.endswith("7.ts") and time.time() - d0 > 14: time.sleep(.5); continue
                    z = int((t + 12 + time.time() - t0) * DEBIT); s.wfile.write(TS[o:z]); o = z; time.sleep(.1)
            except Exception: pass
            return
        if p == "/j.js": b = open(D + p, "rb").read(); s.send_response(200); s.send_header("Content-Type", "text/javascript"); s.send_header("Content-Length", str(len(b))); s.end_headers(); s.wfile.write(b); return
        if p.endswith("/62.m3u8"):
            b = ("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:5\n#EXT-X-MEDIA-SEQUENCE:0\n" + "".join("#EXTINF:4.0,\n/chrono/%d.ts\n" % i for i in range(16)) + "#EXT-X-ENDLIST\n").encode(); s.send_response(200); s.send_header("Content-Length", str(len(b))); s.end_headers(); s.wfile.write(b); return
        if p.startswith("/chrono/"): b = open(D + p, "rb").read(); s.send_response(200); s.send_header("Content-Length", str(len(b))); s.end_headers(); s.wfile.write(b); return
        if p.startswith("/timeshift/"):   # enregistrement coupé par le serveur au bout de 68 s, à partir de n'importe quelle minute
            if not p.endswith(".m3u8"): s.send_response(404); s.send_header("Content-Length", "0"); s.end_headers(); return
            k = int(p.split("/")[5][-2:]) * 15; b = ("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:5\n#EXT-X-MEDIA-SEQUENCE:0\n" + "".join("#EXT-X-DISCONTINUITY\n#EXTINF:4.0,\n/seg/%d.ts\n" % (i % 30) for i in range(k, k + 17)) + "#EXT-X-ENDLIST\n").encode()
            s.send_response(200); s.send_header("Content-Length", str(len(b))); s.end_headers(); s.wfile.write(b); return
        if re.match(r"/live/a/b/[01345]\.m3u8$", p):   # liste glissante, panne de 10 s
            k = int((time.time() - T0) / 4) + 4; pan = p.endswith("/3.m3u8") and 14 < (time.time() - s_debut(p)) < 24; b = b"" if pan else ("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:5\n#EXT-X-MEDIA-SEQUENCE:%d\n" % (k - 4) + "".join("#EXTINF:4.0,\n/seg/%d.ts\n" % i for i in range(k - 4, k))).encode()
            s.send_response(503 if pan else 200); s.send_header("Content-Length", str(len(b))); s.end_headers(); s.wfile.write(b); return
        if p.startswith("/seg/"): b = seg(int(p[5:-3]) % 30); s.send_response(200); s.send_header("Content-Length", str(len(b))); s.end_headers(); s.wfile.write(b); return
        if p.startswith("/live/") and p.endswith(".m3u8"): s.send_response(302); s.send_header("Location", HLS); s.send_header("Content-Length", "0"); s.end_headers(); return
        b = M.encode() if p == "/liste.m3u" else xml().encode() if p == "/guide.xml" else open(D + ("/chrono/c.mkv" if p.endswith("62.mkv") else "/film.mkv"), "rb").read() if p.endswith(".mkv") else None; c = 200; h = {}
        if b is None: b = b"absent"; c = 404
        r = s.headers.get("Range")
        if r and c == 200: a, z = r[6:].split("-"); n = len(b); a = int(a or 0); z = min(int(z or n - 1), n - 1); h["Content-Range"] = "bytes %d-%d/%d" % (a, z, n); b = b[a:z + 1]; c = 206
        s.send_response(c); s.send_header("Accept-Ranges", "bytes"); [s.send_header(k, v) for k, v in h.items()]; s.send_header("Content-Length", str(len(b))); s.end_headers()
        try: s.wfile.write(b)
        except Exception: pass
http.server.ThreadingHTTPServer(("127.0.0.1", 8991), H).serve_forever()
