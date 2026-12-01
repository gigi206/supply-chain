# Miroir par empreinte privé, remplaçant local (restes, deuxième passe, 01/12/2026). HTTP simple sur 127.0.0.1 seulement :
# sert les fichiers d'un dossier sous leur chemin (sha256/<hex>), répond à HEAD et à GET, 404 sinon. Journal en JSON, une ligne
# par requête : méthode, chemin, statut, agent, et le seul schéma de l'en-tête Authorization (« absente », « Basic »,
# « Bearer »…). Aucune valeur d'identifiant n'est écrite.
# Usage : python3 -I serveur-miroir.py <port> <dossier servi> <journal> [exiger=<verrou.json>] [hote=<adresse 127.x.y.z>]
# (Ajouté pour les restes, quatrième passe : « exiger » demande le basique de la première entrée du verrou JSON, et répond
#  401 sans le fichier sinon ; le journal note alors « absente », « Basic juste » ou « <schéma> fausse ». « hote » change
#  l'adresse d'écoute, limitée à 127.0.0.0/8. Sans ces options, rien ne change.)
import base64
import http.server
import json
import os
import sys
import time

port, racine, journal = int(sys.argv[1]), os.path.realpath(sys.argv[2]), sys.argv[3]
options = dict(a.split("=", 1) for a in sys.argv[4:])
hote = options.get("hote", "127.0.0.1")
if not hote.startswith("127."):
    sys.exit("hote hors de 127.0.0.0/8 : refusé")
attendu = None
if "exiger" in options:
    b = json.load(open(options["exiger"]))["artifacts"][0]["auth"]["basic"]
    attendu = "Basic " + base64.b64encode(f"{b['username']}:{b['password']}".encode()).decode()


class Miroir(http.server.BaseHTTPRequestHandler):
    def _servir(self, corps):
        chemin = self.path.split("?", 1)[0]
        f = os.path.realpath(os.path.join(racine, chemin.lstrip("/")))
        trouve = f.startswith(racine + os.sep) and os.path.isfile(f)
        statut = 200 if trouve else 404
        a = self.headers.get("Authorization")
        schema = "absente" if a is None else (a.split(" ", 1)[0] or "vide")
        if attendu is not None:
            if a is not None:
                schema += " juste" if a == attendu else " fausse"
            if a != attendu:
                trouve, statut = False, 401
        with open(journal, "a", encoding="utf-8") as j:
            j.write(json.dumps({"t": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "port": port,
                                "methode": self.command, "chemin": chemin, "auth": schema, "statut": statut,
                                "agent": self.headers.get("User-Agent", "")}, ensure_ascii=False) + "\n")
        self.send_response(statut)
        if trouve:
            with open(f, "rb") as g:
                donnees = g.read()
            self.send_header("Content-Length", str(len(donnees)))
            self.end_headers()
            if corps:
                self.wfile.write(donnees)
        else:
            if statut == 401:
                self.send_header("WWW-Authenticate", 'Basic realm="miroir"')
            self.send_header("Content-Length", "0")
            self.end_headers()

    def do_GET(self):
        self._servir(True)

    def do_HEAD(self):
        self._servir(False)

    def log_message(self, format, *args):  # le journal JSON ci-dessus remplace celui de http.server
        del format, args


print(f"miroir à l'écoute sur {hote}:{port}" + (" (basique exigé)" if attendu is not None else ""), flush=True)
http.server.ThreadingHTTPServer((hote, port), Miroir).serve_forever()
