"""Constructions hors réseau dans des images officielles, épinglées par digest, jetables (podman sans privilège, --network=none).

Rien n'est installé dans le système. Les sources sont copiées, la fermeture est montée en lecture seule, ni le dépôt ni le dossier
personnel ne sont montés. Le mandataire de rejeu (quand un outil n'a pas de mode hors ligne) tourne dans un second conteneur qui
partage la seule boucle locale, et ne sert que les adresses de la fermeture.

Usage : conteneurs.py tirer | versions | retirer
"""
import json
import subprocess
import sys
import time
import uuid

import hors_reseau_git as G

# manifeste linux/amd64 de chaque étiquette, relevé le 25/11/2026 à 19:23 UTC (crane digest --platform linux/amd64)
IMAGES = {"ruby": "docker.io/library/ruby@sha256:139074d0102f33fa046487bc366eef61fe127b24b3fce23d9ead8c3f01d6156e",  # 4.0-trixie
          "node": "docker.io/library/node@sha256:cf8b3006b7a76f12dee020c7937e045a55cb9080456a26b480e2f536968eb1b5",  # 22-trixie
          "pnpm": "ghcr.io/pnpm/pnpm@sha256:31cbb105d08d57866635f5e35e80cc17eff3de13ac26e719a58c173d8f824ae0",  # 11.20.0
          "uv": "ghcr.io/astral-sh/uv@sha256:93e25c54876defa4e0d9d0fe31d653a0a7f4da109133fa22f32227c4b1a9708e",  # python3.13-trixie-slim
          "composer": "docker.io/library/composer@sha256:00c34bf107ea859ce808b598ac1edad6ad3879136fc4425c8c8ab3cfb45b1b83",  # 2
          "maven": "docker.io/library/maven@sha256:80034909d9a9f0b89d3d2c583f07f3b7650309bc4e6b886ad5b860b9e1bfa439"}  # 3.9-eclipse-temurin-21
DUR = ["--rm", "--pull=never", "--cap-drop=all", "--security-opt=no-new-privileges", "--pids-limit=4096"]
TEMOIN = "echo TEMOIN interfaces $(awk -F: 'NR>2{print $1}' /proc/net/dev | tr -d ' ' | tr '\\n' ' ') resolution $(getent hosts github.com >/dev/null 2>&1 && echo OUI || echo non); "

REJEU = G.SERVEUR.replace('p = os.path.realpath(os.path.join(racine, "npm", c.lstrip("/")))', 'p = os.path.realpath(os.path.join(racine, "absent", c.lstrip("/")))')


def podman(*a, **k):
    return subprocess.run(["podman", *a], capture_output=True, text=True, **k)


def lancer(image, t, script, env=None, montages=(), carte=None, delai=1500):
    """Script sh dans l'image, sans réseau. t/src est /src (écriture), t est /t. carte : {adresse: fichier sous /deps} pour le rejeu."""
    reseau, mandataire = "none", None
    env = dict(env or {})
    if carte is not None:
        cert, ac = G.certificat(t, {u.split("/")[2] for u in carte} or {"banc.invalid"})
        (t / "serveur.py").write_text(REJEU)
        (t / "carte.json").write_text(json.dumps(carte))
        mandataire = "rejeu-" + uuid.uuid4().hex[:8]
        p = podman("run", "-d", "--name", mandataire, *DUR, "--network=none", "-v", f"{t}:/t:ro", *[x for m in montages for x in ("-v", m)], IMAGES["uv"],
                   "python3", "-I", "/t/serveur.py", "/deps", "4873", "/t/carte.json", "/t/" + cert.name)
        if p.returncode:
            raise RuntimeError(p.stderr)
        time.sleep(1.5)
        reseau = "container:" + mandataire
        env |= {"HTTPS_PROXY": "http://127.0.0.1:4873", "https_proxy": "http://127.0.0.1:4873", "SSL_CERT_FILE": "/t/ac.pem", "NODE_EXTRA_CA_CERTS": "/t/ac.pem", "CURL_CA_BUNDLE": "/t/ac.pem"}
    try:
        p = podman("run", *DUR, f"--network={reseau}", "-v", f"{t}:/t", "-v", f"{t}/src:/src", "-w", "/src", *[x for m in montages for x in ("-v", m)],
                   *[x for k, v in env.items() for x in ("-e", f"{k}={v}")], "--entrypoint", "/bin/sh", IMAGES[image], "-euc", TEMOIN + script, timeout=delai)
        s = p.stdout + p.stderr
        if mandataire:
            s += "\n".join("REJEU " + l for l in podman("logs", mandataire).stderr.splitlines() if "SERVEUR" in l)
        return p.returncode, s
    finally:
        if mandataire:
            podman("rm", "-f", "-t", "0", mandataire)


def demandes(sortie):
    """Adresses demandées au rejeu : [(code, hôte, chemin)]."""
    import re
    return [(m.group(3), m.group(1), m.group(2)) for m in re.finditer(r'REJEU SERVEUR (\S+) "(?:GET|HEAD|CONNECT) (\S+) HTTP/1\.\d" (\d+)', sortie)]


if __name__ == "__main__":
    if sys.argv[1:] == ["tirer"]:
        for n, i in IMAGES.items():
            p = podman("pull", "-q", i, timeout=1800)
            print(n, i, p.returncode, (p.stdout or p.stderr).strip()[-80:], flush=True)
    elif sys.argv[1:] == ["versions"]:
        for n, c in (("ruby", "ruby -v; bundle -v"), ("node", "node -v; yarn -v; python3 -V; gcc --version | head -1"), ("pnpm", "pnpm -v; node -v"), ("uv", "uv --version; python3 -V"), ("composer", "composer --version; git --version"),
                     ("maven", "mvn -v | head -1; java -version 2>&1 | head -1")):
            p = podman("run", *DUR, "--network=none", "-e", "HOME=/tmp", "-e", "COREPACK_ENABLE_NETWORK=0", "--entrypoint", "/bin/sh", IMAGES[n], "-c", TEMOIN + c)
            print(n, p.returncode, p.stdout.strip().replace("\n", " | "), p.stderr.strip()[-200:])
    elif sys.argv[1:] == ["retirer"]:
        for n, i in IMAGES.items():
            print(n, podman("rmi", i).returncode)
