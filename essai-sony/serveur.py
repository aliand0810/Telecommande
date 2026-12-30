"""faux fournisseur : rediffusions .ts (coupées au bout de 150 s) et .m3u8"""
import http.server, os, re
D = os.path.dirname(os.path.abspath(__file__)); B = open(D + "/long.ts", "rb").read(); BPS = len(B) / 900
class H(http.server.BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"
    def log_message(s, *a): print(s.path, s.headers.get("Range"), flush=True)
    def do_GET(s):
        p = s.path.split("?")[0]; m = re.match(r"/timeshift/u/p/\d+/\S+?:(\d\d)-(\d\d)/(\d+)\.(ts|m3u8)", p); b = None
        if m and m[4] == "ts" and m[3] == "9":
            k = int(m[2]) * 60; b = B[int(k * BPS) // 188 * 188:int((k + 150) * BPS) // 188 * 188]; s.send_response(200); s.send_header("Content-Type", "video/mp2t"); s.send_header("Connection", "close"); s.end_headers(); s.close_connection = True
            try: s.wfile.write(b)
            except Exception: pass
            return
        if m and m[4] == "m3u8" and m[3] == "8": n = int(m[2]) * 10; b = ("#EXTM3U\n#EXT-X-VERSION:3\n#EXT-X-TARGETDURATION:7\n#EXT-X-MEDIA-SEQUENCE:0\n" + "".join("#EXTINF:6.0,\n/seg/%03d.ts\n" % i for i in range(n, 148)) + "#EXT-X-ENDLIST\n").encode()
        if p == "/live/u/p/5.ts":
            import time; s.send_response(200); s.send_header("Content-Type", "video/mp2t"); s.send_header("Connection", "close"); s.end_headers(); s.close_connection = True; t0 = time.time(); o = 0
            try:
                while o < len(B): z = int((time.time() - t0 + 15) * BPS) // 188 * 188; s.wfile.write(B[o:z]); o = z; time.sleep(.2)
            except Exception: pass
            return
        if p.startswith("/espn/"): b = open(D + "/match.json", "rb").read() if "summary" in p else b'{"events":[]}'
        if p.startswith("/seg/"): f = D + "/s" + p[5:]; b = open(f, "rb").read() if os.path.exists(f) else None
        s.send_response(200 if b else 404); s.send_header("Content-Length", str(len(b or b""))); s.end_headers(); s.wfile.write(b or b"")
http.server.ThreadingHTTPServer(("0.0.0.0", 8991), H).serve_forever()
