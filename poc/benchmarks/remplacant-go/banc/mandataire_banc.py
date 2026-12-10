"""Mandataire de registres du banc, disposition Nexus (celle du banc de Hermeto : /repository/<type>-proxy/…), en TLS.

Mode « amont » : va chercher à l'amont (réseau) ce qu'il n'a pas encore, en garde une copie, puis la sert.
Mode « copie » : ne sert que sa copie (404 sinon) ; c'est le mode des passages mesurés, sous unshare -rn. Une réponse
  capturée en mode relais rend aussi son code, son Content-Type et son Location (fichier .meta).
Mode « relais » (vrai Nexus, décision du propriétaire du 04/12/2026) : passe chaque requête à --nexus URL (Host d'origine,
  X-Forwarded-Proto: https sauf --sans-proto), sans suivre les redirections ; avec --capture, garde corps et .meta dans la
  copie (le rejeu sert ensuite ces captures en mode copie).
Chaque requête est journalisée (« <code> <chemin> »). Témoins :
  --altere SUFFIXE : sert le fichier dont le chemin finit par SUFFIXE avec un octet changé ;
  --redirige SUFFIXE : répond 302 vers /hors-prefixe/<chemin> (hors du préfixe du dépôt), qui sert la vraie copie ;
  --absent SUFFIXE : répond 404 pour ce chemin (pas de repli attendu vers le registre) ;
  --interdit SUFFIXE : répond 403 pour ce chemin, après le contrôle de --exige-auth (un artefact refusé par une politique) ;
  --non-autorise S : répond 401 pour tout chemin qui contient S, après le contrôle de --exige-auth (chapitre pip, PW4b) ;
  --index-hors : les liens de fichiers des index pip (« ../../packages/ ») sortent du préfixe des fichiers (« ../../../hors/… ») ;
  --dl-hors : le dl du config.json de cargo désigne une autre origine (127.0.0.2).
  --exige-auth FICHIER : répond 401 à toute demande dont l'en-tête Authorization n'est pas le contenu du fichier
                         (canaris du banc, cadrage-mandataires-identifiants.md) ; le journal note « juste », « fausse » ou
                         « sans », jamais la valeur ;
  --redirige-vers BASE SUFFIXE : répond 302 vers BASE + chemin pour le chemin qui finit par SUFFIXE (autre port ou autre hôte) ;
  --hote IP : adresse d'écoute (127.0.0.1 par défaut) ;
  --note-auth FICHIER : note « juste », « fausse » ou « sans » comme --exige-auth, sans rien exiger (mode relais vers un Nexus
                        qui exige lui-même ; chapitre cargo, mesure D-C4). En mode relais, l'en-tête Authorization du client et
                        le WWW-Authenticate de la réponse sont transmis.
Usage : python3 -I mandataire_banc.py <port> <copie> <journal> <cert.pem> <cle.pem> amont|copie|relais [--altere S] [--redirige S]
        [--absent S] [--nexus URL] [--capture] [--sans-proto]
"""
import http.server
import json
import os
import ssl
import sys
import urllib.error
import urllib.request

DEPOTS = {
    "npm-proxy": "https://registry.npmjs.org/",
    "go-proxy": "https://proxy.golang.org/",
    "rubygems-proxy": "https://rubygems.org/",
    "pypi-proxy": "https://pypi.org/",
    "cargo-proxy": "https://index.crates.io/",
}

port, copie, journal, cert, cle, mode = sys.argv[1:7]
altere = redirige = absent = interdit = nexus = exige = vers = noteauth = non_autorise = None
hote = "127.0.0.1"
capture, proto, index_hors, dl_hors = False, True, False, False
args = sys.argv[7:]
while args:
    if args[0] == "--altere":
        altere, args = args[1], args[2:]
    elif args[0] == "--redirige":
        redirige, args = args[1], args[2:]
    elif args[0] == "--absent":
        absent, args = args[1], args[2:]
    elif args[0] == "--interdit":
        interdit, args = args[1], args[2:]
    elif args[0] == "--nexus":
        nexus, args = args[1].rstrip("/"), args[2:]
    elif args[0] == "--capture":
        capture, args = True, args[1:]
    elif args[0] == "--sans-proto":
        proto, args = False, args[1:]
    elif args[0] == "--index-hors":
        index_hors, args = True, args[1:]
    elif args[0] == "--dl-hors":
        dl_hors, args = True, args[1:]
    elif args[0] == "--exige-auth":
        exige, args = open(args[1]).read().strip(), args[2:]
    elif args[0] == "--redirige-vers":
        vers, args = (args[1].rstrip("/"), args[2]), args[3:]
    elif args[0] == "--hote":
        hote, args = args[1], args[2:]
    elif args[0] == "--note-auth":
        noteauth, args = open(args[1]).read().strip(), args[2:]
    elif args[0] == "--non-autorise":
        non_autorise, args = args[1], args[2:]
    else:
        sys.exit("option inconnue : " + args[0])


def note(code, chemin, h=None):
    suffixe = ""
    ref = exige if exige is not None else noteauth
    if ref is not None and h is not None:
        v = h.get("Authorization")
        suffixe = " sans" if v is None else (" juste" if v == ref else " fausse")
    with open(journal, "a") as j:
        j.write(f"{code} {chemin}{suffixe}\n")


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
        if exige is not None:
            if self.headers.get("Authorization") != exige:
                note(401, chemin, self.headers)
                return self.repondre(401, entetes=[("WWW-Authenticate", 'Basic realm="banc"')])
        if non_autorise and non_autorise in chemin:
            note(401, chemin, self.headers)
            return self.repondre(401, entetes=[("WWW-Authenticate", 'Basic realm="banc"')])
        if vers and vers[1] and chemin.endswith(vers[1]):
            note(302, chemin, self.headers)
            return self.repondre(302, entetes=[("Location", vers[0] + chemin)])
        hors = chemin.startswith("/hors-prefixe/")
        vrai = chemin[len("/hors-prefixe"):] if hors else chemin
        if redirige and not hors and vrai.endswith(redirige):
            note(302, chemin, self.headers)
            return self.repondre(302, entetes=[("Location", "/hors-prefixe" + vrai)])
        if absent and vrai.endswith(absent):
            note(404, chemin, self.headers)
            return self.repondre(404)
        if interdit and vrai.endswith(interdit):
            note(403, chemin, self.headers)
            return self.repondre(403)
        parties = vrai.split("?", 1)[0].split("/", 3)  # "", "repository", "<dépôt>", reste
        if len(parties) != 4 or parties[1] != "repository" or parties[2] not in DEPOTS or ".." in parties[3].split("/"):
            note(404, chemin, self.headers)
            return self.repondre(404)
        reste = vrai.split("/", 3)[3]
        local = os.path.join(copie, parties[2], reste.replace("?", "%3F")) + ".corps"  # un chemin peut être aussi un dossier
        if mode == "relais":
            return self.relayer(chemin, vrai, local)
        meta = {}
        if os.path.isfile(local[:-6] + ".meta"):
            meta = json.load(open(local[:-6] + ".meta"))
        if not os.path.isfile(local):
            if mode != "amont":
                note(404, chemin, self.headers)
                return self.repondre(404)
            try:
                req = urllib.request.Request(DEPOTS[parties[2]] + reste, headers={
                    "User-Agent": "mandataire-banc", "Accept": self.headers.get("Accept", "*/*")})
                with urllib.request.urlopen(req, timeout=120) as r:
                    corps = r.read()
            except urllib.error.HTTPError as e:
                note(e.code, chemin, self.headers)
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
        if index_hors and "/repository/pypi-proxy/simple/" in vrai:
            corps = corps.replace(b'"../../packages/', b'"../../../hors/packages/')
        if dl_hors and vrai.endswith("/repository/cargo-proxy/config.json"):
            corps = corps.replace(b"127.0.0.1:", b"127.0.0.2:")
        code = meta.get("code", 200)
        entetes = [(k, meta[c]) for k, c in (("Content-Type", "type"), ("Location", "location")) if meta.get(c)]
        note(code, chemin, self.headers)
        self.repondre(code, corps, entetes)

    def relayer(self, chemin, vrai, local):
        class SansSuivre(urllib.request.HTTPRedirectHandler):
            def redirect_request(self, *a, **k):
                return None
        req = urllib.request.Request(nexus + vrai, headers={"Host": self.headers.get("Host", ""), "User-Agent": "mandataire-banc",
                                                            "Accept": self.headers.get("Accept", "*/*")})
        if proto:
            req.add_header("X-Forwarded-Proto", "https")
        if self.headers.get("Authorization"):
            req.add_header("Authorization", self.headers.get("Authorization"))
        try:
            r = urllib.request.build_opener(SansSuivre).open(req, timeout=300)
            code, corps, h = r.status, r.read(), r.headers
        except urllib.error.HTTPError as e:
            code, corps, h = e.code, e.read(), e.headers
        meta = {"code": code, "type": h.get("Content-Type"), "location": h.get("Location")}
        if capture and code < 500:
            os.makedirs(os.path.dirname(local), exist_ok=True)
            with open(local + ".partiel", "wb") as f:
                f.write(corps)
            os.replace(local + ".partiel", local)
            json.dump(meta, open(local[:-6] + ".meta", "w"))
        corps2 = corps
        if altere and vrai.endswith(altere):
            b = bytearray(corps2)
            b[len(b) // 2] ^= 1
            corps2 = bytes(b)
        note(code, chemin, self.headers)
        entetes = [(k, meta[c]) for k, c in (("Content-Type", "type"), ("Location", "location")) if meta.get(c)]
        if h.get("WWW-Authenticate"):
            entetes.append(("WWW-Authenticate", h.get("WWW-Authenticate")))
        self.repondre(code, corps2, entetes)


ctx = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
ctx.load_cert_chain(cert, cle)
s = http.server.ThreadingHTTPServer((hote, int(port)), Mandataire)
s.socket = ctx.wrap_socket(s.socket, server_side=True)
print("prêt", flush=True)
s.serve_forever()
