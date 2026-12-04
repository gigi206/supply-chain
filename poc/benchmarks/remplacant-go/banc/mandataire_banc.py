"""Mandataire de registres du banc, disposition Nexus (celle du banc de Hermeto : /repository/<type>-proxy/…), en TLS.

Mode « amont » : va chercher à l'amont (réseau) ce qu'il n'a pas encore, en garde une copie, puis la sert.
Mode « copie » : ne sert que sa copie (404 sinon) ; c'est le mode des passages mesurés, sous unshare -rn.
Chaque requête est journalisée (« <code> <chemin> »). Témoins :
  --altere SUFFIXE : sert le fichier dont le chemin finit par SUFFIXE avec un octet changé ;
  --redirige SUFFIXE : répond 302 vers /hors-prefixe/<chemin> (hors du préfixe du dépôt), qui sert la vraie copie ;
  --absent SUFFIXE : répond 404 pour ce chemin (pas de repli attendu vers le registre).
Usage : python3 -I mandataire_banc.py <port> <copie> <journal> <cert.pem> <cle.pem> amont|copie [--altere S] [--redirige S] [--absent S]
"""
import http.server
import os
import ssl
import sys
import urllib.error
import urllib.request

DEPOTS = {
    "npm-proxy": "https://registry.npmjs.org/",
    "go-proxy": "https://proxy.golang.org/",
    "rubygems-proxy": "https://rubygems.org/",
}

port, copie, journal, cert, cle, mode = sys.argv[1:7]
altere = redirige = absent = None
args = sys.argv[7:]
while args:
    if args[0] == "--altere":
        altere, args = args[1], args[2:]
    elif args[0] == "--redirige":
        redirige, args = args[1], args[2:]
    elif args[0] == "--absent":
        absent, args = args[1], args[2:]
    else:
        sys.exit("option inconnue : " + args[0])


def note(code, chemin):
    with open(journal, "a") as j:
        j.write(f"{code} {chemin}\n")


class Mandataire(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def repondre(self, code, corps=b"", entetes=()):
        self.send_response(code)
        for k, v in entetes:
            self.send_header(k, v)
        self.send_header("Content-Length", str(len(corps)))
        self.end_headers()
        self.wfile.write(corps)

    def do_GET(self):
        chemin = self.path
        hors = chemin.startswith("/hors-prefixe/")
        vrai = chemin[len("/hors-prefixe"):] if hors else chemin
        if redirige and not hors and vrai.endswith(redirige):
            note(302, chemin)
            return self.repondre(302, entetes=[("Location", "/hors-prefixe" + vrai)])
        if absent and vrai.endswith(absent):
            note(404, chemin)
            return self.repondre(404)
        parties = vrai.split("?", 1)[0].split("/", 3)  # "", "repository", "<dépôt>", reste
        if len(parties) != 4 or parties[1] != "repository" or parties[2] not in DEPOTS or ".." in parties[3].split("/"):
            note(404, chemin)
            return self.repondre(404)
        reste = vrai.split("/", 3)[3]
        local = os.path.join(copie, parties[2], reste.replace("?", "%3F")) + ".corps"  # un chemin peut être aussi un dossier
        if not os.path.isfile(local):
            if mode != "amont":
                note(404, chemin)
                return self.repondre(404)
            try:
                req = urllib.request.Request(DEPOTS[parties[2]] + reste, headers={
                    "User-Agent": "mandataire-banc", "Accept": self.headers.get("Accept", "*/*")})
                with urllib.request.urlopen(req, timeout=120) as r:
                    corps = r.read()
            except urllib.error.HTTPError as e:
                note(e.code, chemin)
                return self.repondre(e.code)
            os.makedirs(os.path.dirname(local), exist_ok=True)
            with open(local + ".partiel", "wb") as f:
                f.write(corps)
            os.replace(local + ".partiel", local)
        corps = open(local, "rb").read()
        if altere and vrai.endswith(altere):
            b = bytearray(corps)
            b[len(b) // 2] ^= 1
            corps = bytes(b)
        note(200, chemin)
        self.repondre(200, corps)


ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(cert, cle)
s = http.server.ThreadingHTTPServer(("127.0.0.1", int(port)), Mandataire)
s.socket = ctx.wrap_socket(s.socket, server_side=True)
print("prêt", flush=True)
s.serve_forever()
