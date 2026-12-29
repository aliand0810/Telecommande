"""Faux fournisseur pour les essais dans le simulateur : catalogue, guide et vidéo de mire."""
import http.server, os, time
D = os.path.dirname(os.path.abspath(__file__)); HLS = "https://devstreaming-cdn.apple.com/videos/streaming/examples/img_bipbop_adv_example_ts/master.m3u8"
G = [("FR| TNT", "Chaine Une HD"), ("FR| TNT", "Chaine Deux HD"), ("FR| SPORT", "Sport Un"), ("FR| SPORT", "Sport Deux"), ("FR| INFO", "Info Direct"), ("FR| ENFANTS", "Dessins")]
B = "http://127.0.0.1:8991"
M = '#EXTM3U url-tvg="%s/guide.xml"\n' % B + "".join('#EXTINF:-1 tvg-id="C%d.fr" group-title="%s",%s\n%s/live/a/b/%d.m3u8\n' % (i, g, n, B, i) for i, (g, n) in enumerate(G)) + '#EXTINF:-1 group-title="FILMS",Film de mire (2021)\n%s/movie/a/b/77.mkv\n#EXTINF:-1 group-title="FILMS",Documentaire (2020)\n%s/movie/a/b/78.mkv\n' % (B, B)
def xml():
    t = time.time() - 5400; f = lambda x: time.strftime("%Y%m%d%H%M%S +0000", time.gmtime(x)); o = '<?xml version="1.0"?><tv>'
    for i in range(6): o += '<channel id="C%d.fr"><display-name>C%d</display-name></channel>' % (i, i)
    for i in range(6):
        for k in range(8): o += '<programme start="%s" stop="%s" channel="C%d.fr"><title>Programme %d &amp; suite</title><desc>Description du programme.</desc><category>Magazine</category></programme>' % (f(t + k * 3600), f(t + k * 3600 + 3600), i, k + 1)
    return o + "</tv>"
T0 = time.time(); N = {}; TS = open(D + "/direct.ts", "rb").read(); DEBIT = len(TS) / 120
CLES = [o for o in range(0, len(TS), 188) if TS[o + 1] & 0x5F == 0x41 and TS[o + 2] == 0 and TS[o + 3] & 0x20 and TS[o + 4] and TS[o + 5] & 0x40] + [len(TS)]
def seg(i): return TS[:564] + TS[CLES[i * 2]:CLES[i * 2 + 2]]
DB = {}
def s_debut(p): return DB.setdefault(p, time.time())
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(s, *a): print(s.path, s.headers.get("Range"), flush=True)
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
        if p == "/live/a/b/3.m3u8":   # liste glissante, panne de 10 s
            k = int((time.time() - T0) / 4) + 4; pan = 14 < (time.time() - s_debut(p)) < 24; b = b"" if pan else ("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:5\n#EXT-X-MEDIA-SEQUENCE:%d\n" % (k - 4) + "".join("#EXTINF:4.0,\n/seg/%d.ts\n" % i for i in range(k - 4, k))).encode()
            s.send_response(503 if pan else 200); s.send_header("Content-Length", str(len(b))); s.end_headers(); s.wfile.write(b); return
        if p == "/live/a/b/8.m3u8": b = ("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:5\n" + "".join("#EXTINF:4.0,\n/seg/%d.ts\n" % i for i in range(30)) + "#EXT-X-ENDLIST\n").encode(); s.send_response(200); s.send_header("Content-Length", str(len(b))); s.end_headers(); s.wfile.write(b); return
        if p.startswith("/live/a/b/9."):
            if p.endswith("m3u8"): s.send_response(404); s.send_header("Content-Length", "0"); s.end_headers(); return
            X = open(D + "/direct2.ts", "rb").read(); q = len(X) / 120; s.send_response(200); s.send_header("Content-Type", "video/mp2t"); s.send_header("Connection", "close"); s.end_headers(); s.close_connection = True; o = 0; t0 = time.time()
            try:
                while o < len(X): z = int((12 + time.time() - t0) * q); s.wfile.write(X[o:z]); o = z; time.sleep(.1)
            except Exception: pass
            return
        if p.startswith("/seg/"): b = seg(int(p[5:-3]) % 30); s.send_response(200); s.send_header("Content-Length", str(len(b))); s.end_headers(); s.wfile.write(b); return
        if p.startswith("/live/") and p.endswith(".m3u8"): s.send_response(302); s.send_header("Location", HLS); s.send_header("Content-Length", "0"); s.end_headers(); return
        b = M.encode() if p == "/liste.m3u" else xml().encode() if p == "/guide.xml" else open(D + "/film.mkv", "rb").read() if p.endswith(".mkv") else None; c = 200; h = {}
        if b is None: b = b"absent"; c = 404
        r = s.headers.get("Range")
        if r and c == 200: a, z = r[6:].split("-"); n = len(b); a = int(a or 0); z = min(int(z or n - 1), n - 1); h["Content-Range"] = "bytes %d-%d/%d" % (a, z, n); b = b[a:z + 1]; c = 206
        s.send_response(c); s.send_header("Accept-Ranges", "bytes"); [s.send_header(k, v) for k, v in h.items()]; s.send_header("Content-Length", str(len(b))); s.end_headers()
        try: s.wfile.write(b)
        except Exception: pass
http.server.ThreadingHTTPServer(("127.0.0.1", 8991), H).serve_forever()
