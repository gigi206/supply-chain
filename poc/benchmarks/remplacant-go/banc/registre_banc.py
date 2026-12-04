"""Dispositif du banc (pas l'outil) : registre npm en lecture seule sur 127.0.0.1, qui ne sert que les fichiers .tgz d'un dossier
deps/npm (forme <nom>/-/<base>-<version>.tgz) ; toute autre demande reçoit 404. Chaque demande est journalisée.
Usage : python3 -I registre_banc.py <deps/npm> <port> <journal>"""
import http.server, pathlib, sys, urllib.parse
racine, port, journal = pathlib.Path(sys.argv[1]).resolve(), int(sys.argv[2]), open(sys.argv[3], "a", buffering=1)
class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        c = urllib.parse.unquote(urllib.parse.urlsplit(self.path).path).lstrip("/")
        p = (racine / c).resolve()
        ok = c.endswith(".tgz") and racine in p.parents and p.is_file()
        journal.write(f"{200 if ok else 404} {self.path}\n")
        if not ok:
            self.send_response(404); self.end_headers(); return
        b = p.read_bytes()
        self.send_response(200); self.send_header("Content-Type", "application/octet-stream"); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    do_HEAD = do_GET
    def log_message(self, *a): pass
http.server.ThreadingHTTPServer(("127.0.0.1", port), H).serve_forever()
