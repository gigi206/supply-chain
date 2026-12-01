"""Serveur de remplacement du Nexus des essais de Hermeto (témoin generic, 01/12/2026).

HTTPS sur 127.0.0.1 seulement, certificat auto-signé. Sert un seul fichier, au chemin de l'URL du verrou, et exige
l'authentification de la première entrée du verrou (basique ou porteur), lue dans le verrou JSON. Journalise chaque requête
en JSON (heure, port, méthode, chemin, authentification absente, juste ou fausse, statut), sans aucune valeur
d'identifiant.

Usage : python3 -I serveur-auth.py <port> <verrou.json> <fichier servi> <cert.pem> <cle.pem> <journal> [http]

(Ajouté pour les restes qui demandent sudo : un septième argument « http » sert en HTTP simple, toujours sur 127.0.0.1 ; le
certificat et la clé sont alors ignorés. Sans lui, rien ne change.)
"""

import base64
import json
import ssl
import sys
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import urlsplit

port, verrou, servi, cert, cle, journal = sys.argv[1:7]
http_simple = sys.argv[7:8] == ["http"]
entree = json.load(open(verrou))["artifacts"][0]
chemin = urlsplit(entree["download_url"]).path
a = entree.get("auth", {})
if "basic" in a:
    attendu_nom = "Authorization"
    jeton = f"{a['basic']['username']}:{a['basic']['password']}".encode()
    attendu = "Basic " + base64.b64encode(jeton).decode()
    defi = 'Basic realm="temoin"'
elif "bearer" in a:
    attendu_nom = a["bearer"].get("header") or "Authorization"
    attendu = a["bearer"]["value"]
    defi = 'Bearer realm="temoin"'
else:
    attendu_nom, attendu, defi = None, None, None
donnees = open(servi, "rb").read()


class Gestionnaire(BaseHTTPRequestHandler):
    def _repondre(self, corps):
        recu = self.headers.get(attendu_nom) if attendu_nom else None
        etat = "absente" if recu is None else ("juste" if recu == attendu else "fausse")
        if self.path.split("?")[0] != chemin:
            statut = 404
        elif attendu is not None and etat != "juste":
            statut = 401
        else:
            statut = 200
        self.send_response(statut)
        if statut == 401:
            self.send_header("WWW-Authenticate", str(defi))
        self.send_header("Content-Length", str(len(donnees) if statut == 200 else 0))
        self.end_headers()
        if corps and statut == 200:
            self.wfile.write(donnees)
        with open(journal, "a") as j:
            j.write(json.dumps({"t": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()), "port": int(port),
                                "methode": self.command, "chemin": self.path, "auth": etat, "statut": statut,
                                "agent": self.headers.get("User-Agent", "")}) + "\n")

    def do_GET(self):
        self._repondre(True)

    def do_HEAD(self):
        self._repondre(False)

    def log_message(self, format, *args):  # noqa: A002 (signature de la classe de base)
        del format, args


serveur = ThreadingHTTPServer(("127.0.0.1", int(port)), Gestionnaire)
if not http_simple:
    contexte = ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    contexte.load_cert_chain(cert, cle)
    serveur.socket = contexte.wrap_socket(serveur.socket, server_side=True)
print(f"écoute 127.0.0.1:{port}{' (HTTP)' if http_simple else ''} ; chemin {chemin} ; authentification {'basique' if 'basic' in a else 'porteur' if 'bearer' in a else 'aucune'}", flush=True)
serveur.serve_forever()
