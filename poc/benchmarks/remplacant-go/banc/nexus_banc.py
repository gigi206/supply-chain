"""Configuration du vrai Nexus du banc (décision du propriétaire « Vrai Nexus (Recommandé) », 04/12/2026), sur le modèle de
tests/nexusserver/configure.py de Hermeto, en bibliothèque standard seule :
  attente de l'état « writable », mot de passe initial lu dans le conteneur, nouveau mot de passe administrateur tiré au
  hasard et gardé dans un fichier 0600 (jamais affiché), acceptation de l'EULA (accord du propriétaire), lecture anonyme,
  dépôts supprimés puis recréés : npm, pypi, go, rubygems et cargo, mandataires, SANS authentification (Hermeto pose
  requireAuthentication pour cargo ; closure refuse les identifiants et Konflux n'en envoie pas).
Usage : python3 -I nexus_banc.py <url http de Nexus> <conteneur> <fichier du mot de passe>
"""
import base64
import json
import os
import secrets
import subprocess
import sys
import time
import urllib.error
import urllib.request

base, conteneur, secret = sys.argv[1].rstrip("/"), sys.argv[2], sys.argv[3]
DEPOTS = [("npm", "npm-proxy", "https://registry.npmjs.org"), ("pypi", "pypi-proxy", "https://pypi.org"),
          ("go", "go-proxy", "https://proxy.golang.org"), ("rubygems", "rubygems-proxy", "https://rubygems.org"),
          ("cargo", "cargo-proxy", "https://index.crates.io")]


def appel(methode, chemin, mdp, corps=None, type_="application/json"):
    donnees = None if corps is None else (corps.encode() if isinstance(corps, str) else json.dumps(corps).encode())
    req = urllib.request.Request(base + chemin, data=donnees, method=methode)
    req.add_header("Authorization", "Basic " + base64.b64encode(f"admin:{mdp}".encode()).decode())
    if donnees is not None:
        req.add_header("Content-Type", type_)
    with urllib.request.urlopen(req, timeout=60) as r:
        t = r.read()
        return json.loads(t) if t and r.headers.get("Content-Type", "").startswith("application/json") else None


fin = time.time() + 600
while True:
    try:
        with urllib.request.urlopen(base + "/service/rest/v1/status/writable", timeout=10) as r:
            if r.status == 200:
                break
    except (urllib.error.URLError, ConnectionError, TimeoutError):
        pass
    if time.time() > fin:
        sys.exit("Nexus non prêt après 600 s")
    time.sleep(5)
print("Nexus prêt", flush=True)

if os.path.exists(secret):
    mdp = open(secret).read().strip()
else:
    initial = ""
    for _ in range(24):
        r = subprocess.run(["podman", "exec", conteneur, "cat", "/nexus-data/admin.password"], capture_output=True, text=True)
        if r.returncode == 0 and r.stdout.strip():
            initial = r.stdout.strip()
            break
        time.sleep(5)
    if not initial:
        sys.exit("mot de passe initial introuvable")
    mdp = secrets.token_urlsafe(24)
    fd = os.open(secret, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    os.write(fd, mdp.encode())
    os.close(fd)
    appel("PUT", "/service/rest/v1/security/users/admin/change-password", initial, mdp, "text/plain")
    print("mot de passe administrateur changé (fichier 0600)", flush=True)

eula = appel("GET", "/service/rest/v1/system/eula", mdp)
if not eula.get("accepted"):
    eula["accepted"] = True
    appel("POST", "/service/rest/v1/system/eula", mdp, eula)
print("EULA acceptée", flush=True)
appel("PUT", "/service/rest/v1/security/anonymous", mdp, {"enabled": True, "userId": "anonymous", "realmName": "NexusAuthorizingRealm"})
print("lecture anonyme ouverte", flush=True)
for d in appel("GET", "/service/rest/v1/repositories", mdp) or []:
    appel("DELETE", f"/service/rest/v1/repositories/{d['name']}", mdp)
for fmt, nom, amont in DEPOTS:
    p = {"name": nom, "online": True, "storage": {"blobStoreName": "default", "strictContentTypeValidation": True},
         "proxy": {"remoteUrl": amont, "contentMaxAge": 1440, "metadataMaxAge": 1440},
         "negativeCache": {"enabled": True, "timeToLive": 1440}, "httpClient": {"blocked": False, "autoBlock": True}}
    if fmt == "cargo":
        p["cargo"] = {"requireAuthentication": False}
    appel("POST", f"/service/rest/v1/repositories/{fmt}/proxy", mdp, p)
    print(f"dépôt {nom} ({fmt}) -> {amont}", flush=True)
