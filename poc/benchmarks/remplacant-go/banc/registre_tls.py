"""Dispositif du banc (pas l'outil) : registre npm en lecture seule, en https sur 127.0.0.1, qui ne sert que les .tgz d'un dossier
deps/npm (forme <nom>/-/<base>-<version>.tgz) ; toute autre demande reçoit 404. Chaque demande est journalisée, avec la présence (jamais la valeur) d'un en-tête Authorization.
Options (mesures YR-C et YR-D de cadrage-yarn-registre.md) :
  --redirige <chemin> <url>   répond 302 vers <url> pour ce chemin (archive servie ailleurs, hors du préfixe) ;
  --remplace <chemin> <fichier>   sert <fichier> à la place de l'archive de ce chemin (archive altérée) ;
  --remplace-yarn <chemin> <fichier>   idem, mais pas au client de closure (User-Agent « closure », network.go), qui reçoit
                                       l'archive d'origine (témoin B7 de cadrage-yarn-registre.md) ; yarn 4.18.0 n'envoie pas
                                       de User-Agent à son nom (mesuré le 07/12/2026, journal du témoin B8).
  --exige-auth <fichier>   répond 401 à toute demande dont l'en-tête Authorization n'est pas le contenu du fichier
                           (identifiants canaris du banc, NB-ID de cadrage-npm-binaire.md) ; journal : juste ou faux ;
  --hote <ip>   adresse d'écoute (127.0.0.1 par défaut).
Usage : python3 -I registre_tls.py <deps/npm> <port> <journal> <certificat> <clé> [options]"""
import http.server, pathlib, ssl, sys, urllib.parse

a = sys.argv[1:]
racine, port, journal = pathlib.Path(a[0]).resolve(), int(a[1]), open(a[2], "a", buffering=1)
cert, cle = a[3], a[4]
redirige, remplace, remplace_yarn = {}, {}, {}
exige, hote = None, "127.0.0.1"
i = 5
while i < len(a):
    if a[i] in ("--exige-auth", "--hote"):
        if a[i] == "--exige-auth":
            exige = pathlib.Path(a[i + 1]).read_text().strip()
        else:
            hote = a[i + 1]
        i += 2
        continue
    if a[i] == "--redirige":
        redirige[a[i + 1]] = a[i + 2]
    elif a[i] == "--remplace":
        remplace[a[i + 1]] = pathlib.Path(a[i + 2])
    elif a[i] == "--remplace-yarn":
        remplace_yarn[a[i + 1]] = pathlib.Path(a[i + 2])
    else:
        sys.exit(f"option inconnue : {a[i]}")
    i += 3


def auth(h):
    """Présence seule de l'en-tête Authorization (jamais sa valeur)."""
    v = h.headers.get("Authorization")
    if v is None:
        return ""
    if exige is None:
        return " (Authorization)"
    return " (Authorization juste)" if v == exige else " (Authorization fausse)"


class H(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        c = urllib.parse.unquote(urllib.parse.urlsplit(self.path).path).lstrip("/")
        if exige is not None and self.headers.get("Authorization") != exige:
            journal.write(f"401{auth(self)} {self.path}\n")
            self.send_response(401); self.send_header("WWW-Authenticate", 'Basic realm="banc"'); self.send_header("Content-Length", "0"); self.end_headers()
            return
        if c in redirige:
            journal.write(f"302{auth(self)} {self.path} -> {redirige[c]}\n")
            self.send_response(302); self.send_header("Location", redirige[c]); self.send_header("Content-Length", "0"); self.end_headers()
            return
        par_yarn = self.headers.get("User-Agent", "") != "closure"
        rempl = remplace.get(c) or (remplace_yarn.get(c) if par_yarn else None)
        p = rempl or (racine / c).resolve()
        ok = c.endswith(".tgz") and (rempl is not None or racine in p.parents) and p.is_file()
        journal.write(f"{200 if ok else 404}{' (remplacé)' if rempl else ''}{auth(self)}{' yarn' if par_yarn else ''} {self.path} [{self.headers.get('User-Agent', '')[:60]}]\n")
        if not ok:
            self.send_response(404); self.send_header("Content-Length", "0"); self.end_headers()
            return
        b = p.read_bytes()
        self.send_response(200); self.send_header("Content-Type", "application/octet-stream"); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)

    do_HEAD = do_GET

    def log_message(self, *a):
        pass


s = http.server.ThreadingHTTPServer((hote, port), H)
ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(cert, cle)
s.socket = ctx.wrap_socket(s.socket, server_side=True)
s.serve_forever()
