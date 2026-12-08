"""Variantes du Nexus de banc pour la mesure D-C4 du chapitre cargo (cadrage-cargo-binaire.md) : lecture anonyme ouverte ou
coupée, dépôt cargo-proxy modifié en place avec requireAuthentication vrai ou faux, utilisateur CANARI (canari-login-7f3a, rôle de lecture
du seul dépôt cargo-proxy). Le mot de passe administrateur est lu dans son fichier 0600 (écrit par nexus_banc.py), jamais
affiché. Bibliothèque standard seule.
Usage : python3 -I nexus_cargo.py <url http de Nexus> <fichier du mot de passe administrateur> anonyme|ferme vrai|faux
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
# le dépôt est modifié en place : supprimé puis recréé, il ne valait plus pour le rôle du canari (403, passage 2 de D-C4)
corps = {
    "name": "cargo-proxy", "online": True, "storage": {"blobStoreName": "default", "strictContentTypeValidation": True},
    "proxy": {"remoteUrl": "https://index.crates.io", "contentMaxAge": 1440, "metadataMaxAge": 1440},
    "negativeCache": {"enabled": True, "timeToLive": 1440}, "httpClient": {"blocked": False, "autoBlock": True},
    "cargo": {"requireAuthentication": exige == "vrai"}}
if appel("GET", "/service/rest/v1/repositories/cargo/proxy/cargo-proxy", ok404=True) is None:
    appel("POST", "/service/rest/v1/repositories/cargo/proxy", corps)
else:
    appel("PUT", "/service/rest/v1/repositories/cargo/proxy/cargo-proxy", corps)
if appel("GET", "/service/rest/v1/security/roles/canari-cargo", ok404=True) is None:
    appel("POST", "/service/rest/v1/security/roles", {
        "id": "canari-cargo", "name": "canari-cargo", "description": "lecture du dépôt cargo-proxy (banc)",
        "privileges": ["nx-repository-view-cargo-cargo-proxy-read", "nx-repository-view-cargo-cargo-proxy-browse"], "roles": []})
if not any(u.get("userId") == "canari-login-7f3a" for u in appel("GET", "/service/rest/v1/security/users?userId=canari-login-7f3a") or []):
    appel("POST", "/service/rest/v1/security/users", {
        "userId": "canari-login-7f3a", "firstName": "canari", "lastName": "banc", "emailAddress": "canari@example.org",
        "password": "canari-mdp-91bd", "status": "active", "roles": ["canari-cargo"]})
print(f"Nexus : lecture anonyme {'ouverte' if anonyme == 'anonyme' else 'coupée'}, cargo-proxy requireAuthentication {exige == 'vrai'}, "
      "utilisateur canari présent")
