"""Variantes du Nexus de banc pour la recapture pip avec les roues (cadrage-pip-binaire.md, « Recapture du vrai Nexus avec les
roues ») : lecture anonyme ouverte ou coupée, dépôt cargo-proxy recréé avec requireAuthentication vrai ou faux, rôle canari-pip
(lecture et parcours de pypi-proxy et de cargo-proxy), utilisateur CANARI canari-login-7f3a. Modèle : nexus_cargo.py, qui
n'accorde que cargo-proxy. Le mot de passe administrateur est lu dans son fichier 0600 (écrit par nexus_banc.py), jamais
affiché. Bibliothèque standard seule.
Usage : python3 -I -B nexus_pip.py <url http de Nexus> <fichier du mot de passe administrateur> anonyme|ferme vrai|faux
"""
import base64
import json
import sys
import urllib.error
import urllib.request

base, secret, anonyme, exige = sys.argv[1].rstrip("/"), sys.argv[2], sys.argv[3], sys.argv[4]
mdp = open(secret).read().strip()


def appel(methode, chemin, corps=None, ok404=False):
    donnees = None if corps is None else json.dumps(corps).encode()
    req = urllib.request.Request(base + chemin, data=donnees, method=methode)
    req.add_header("Authorization", "Basic " + base64.b64encode(f"admin:{mdp}".encode()).decode())
    if donnees is not None:
        req.add_header("Content-Type", "application/json")
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            t = r.read()
            return json.loads(t) if t and r.headers.get("Content-Type", "").startswith("application/json") else None
    except urllib.error.HTTPError as e:
        if ok404 and e.code == 404:
            return None
        raise


appel("PUT", "/service/rest/v1/security/anonymous",
      {"enabled": anonyme == "anonyme", "userId": "anonymous", "realmName": "NexusAuthorizingRealm"})
corps = {
    "name": "cargo-proxy", "online": True, "storage": {"blobStoreName": "default", "strictContentTypeValidation": True},
    "proxy": {"remoteUrl": "https://index.crates.io", "contentMaxAge": 1440, "metadataMaxAge": 1440},
    "negativeCache": {"enabled": True, "timeToLive": 1440}, "httpClient": {"blocked": False, "autoBlock": True},
    "cargo": {"requireAuthentication": exige == "vrai"}}
if appel("GET", "/service/rest/v1/repositories/cargo/proxy/cargo-proxy", ok404=True) is None:
    appel("POST", "/service/rest/v1/repositories/cargo/proxy", corps)
else:
    appel("PUT", "/service/rest/v1/repositories/cargo/proxy/cargo-proxy", corps)
privileges = ["nx-repository-view-pypi-pypi-proxy-read", "nx-repository-view-pypi-pypi-proxy-browse",
              "nx-repository-view-cargo-cargo-proxy-read", "nx-repository-view-cargo-cargo-proxy-browse"]
role = {"id": "canari-pip", "name": "canari-pip", "description": "lecture de pypi-proxy et de cargo-proxy (banc)",
        "privileges": privileges, "roles": []}
if appel("GET", "/service/rest/v1/security/roles/canari-pip", ok404=True) is None:
    appel("POST", "/service/rest/v1/security/roles", role)
else:
    appel("PUT", "/service/rest/v1/security/roles/canari-pip", role)
if not any(u.get("userId") == "canari-login-7f3a" for u in appel("GET", "/service/rest/v1/security/users?userId=canari-login-7f3a") or []):
    appel("POST", "/service/rest/v1/security/users", {
        "userId": "canari-login-7f3a", "firstName": "canari", "lastName": "banc", "emailAddress": "canari@example.org",
        "password": "canari-mdp-91bd", "status": "active", "roles": ["canari-pip"]})
print(f"Nexus : lecture anonyme {'ouverte' if anonyme == 'anonyme' else 'coupée'}, cargo-proxy requireAuthentication {exige == 'vrai'}, "
      "rôle canari-pip (pypi-proxy, cargo-proxy), utilisateur canari présent")
